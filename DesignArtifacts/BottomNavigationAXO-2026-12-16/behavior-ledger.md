# Behavior ledger — bottom navigation repair

| Behavior | State / route owner | Change | Parity |
|---|---|---|---|
| Home destination | PPRootStore selection + UIKit destination stack | Presentation only | Preserved |
| Order History | PPRootStore / existing UIKit route | Icon and dock presentation only | Preserved |
| Inbox | Existing chats route and unread-count source | Visible label becomes Inbox; icon becomes tray | Preserved |
| Profile / Menu | Existing profile tab and PPRootAvatarView | Selected plate surrounds the existing avatar | Preserved |
| Create | PPRootStore.selectTab(.create) → handlePresentCreateOptionPicker() | One SwiftUI Create owner on iOS 17+; UIKit fallback on iOS 15/16 | Preserved |
| Tab reselection | Existing handleTabReselected route | No change | Preserved |
| Unread badge | Existing unreadChatsCount / PPCommandDeckTabBar | Remains attached to Inbox | Preserved |
| Push/pop dock visibility | PPRootSwiftCoordinator and PPRootStore | Remove stale UIKit Create owner on SwiftUI hide/restore | Corrected duplicate owner |
| RTL / LTR | store.languageCode → SwiftUI layoutDirection | Same logical action order; localized Inbox copy | Preserved |
| Cart floating bar | Existing PPCartFloatingBarView state machine | Remains an independent surface | Preserved |

No API, Firebase, Firestore, Cloud Function, backend schema, permission, or deployment behavior was changed.
