# Pure Pets Users iOS — Sticker Send CTA Repair
Date: 2026-12-16
Status: SOURCE PATCH APPLIED — DEVICE BUILD / INTERACTION RETEST PENDING

## User-reported behavior
- In the Users iOS messaging screen, the sticker gallery opens.
- A sticker can be selected and the selected-sticker dock appears.
- Tapping the Send CTA does not result in a sent sticker message.

## Source owner and trace
- Gallery / selected-send CTA: `Pure Pets/MainApp/GEMENI/PPStickerKit.swift`
- Shared composer sheet presentation and callback: `Pure Pets/MainApp/GEMENI/ChatBarView.swift`
- Composer host wiring: `Pure Pets/MainApp/NewChats/SwiftUI/MessagingScreenVC.swift`
- Sticker action relay and existing transport: `Pure Pets/MainApp/NewChats/SwiftUI/PPMessagingScreen.swift`
- Canonical server command owner: sibling `Pure Pets Infra/functions/{chatMessages,supportChatLifecycle}.js`

## Patch applied
File changed:
- `Pure Pets/MainApp/GEMENI/PPStickerKit.swift`

Change:
- The Send CTA now calls `commit(sticker)` with the exact sticker value rendered in the selected dock.
- `commit(_:) ` no longer re-resolves the selected sticker from the mutable store.
- Removed the silent `isVisible` and `scenePhase == .active` early-return gates from the CTA action. The button only exists in the visible selected-sticker dock; UIKit/iOS already prevents normal user interaction while the scene is inactive.
- Retained the `!isSending` and `!didSend` guards to prevent duplicate taps.
- Retained the same message ID across retries, the sending state, failure state, and success dismissal behavior.
- The completion handler still avoids updating a stage that has disappeared.

## Contract review
- Confirmed the existing relay connects the selected sticker to `sendStickerThroughExistingPipeline`.
- Confirmed the iOS message uses the established sticker type value 10, canonical `fileURL`, and `stickerStoragePath`.
- Read the Infra-owned general and support command validators: both recognize type 10 and require a canonical sticker Storage reference. No backend contract edit was made.
- No direct Firestore write, Storage rule change, fallback sender, deployment, or schema migration introduced.

## Verification
| Check | Result |
|---|---|
| Source diff reviewed | PASS |
| `git diff --check` for changed file | PASS |
| Existing relay / host callback path traced | PASS |
| Infra general/support sticker contract reviewed | PASS |
| Swift compile / iOS build | NOT RUN |
| Device installation | NOT RUN |
| Physical Send tap and server-confirmed message | PENDING |

The repository policy requires the user to invoke the approved `run ios users` shortcut in the current turn before the Debug build/install/launch workflow. Do not claim runtime verification until the device tap is exercised and the message is confirmed in the conversation.

## Next verification sequence
1. User invokes `run ios users` to rebuild, install and launch the Users iOS app on its paired physical device.
2. Open a conversation, expand attachments, open Stickers, select one sticker and tap Send.
3. Verify the CTA immediately enters its sending state and disables duplicate taps.
4. Verify the sticker appears once in the transcript and is server-confirmed.
5. Verify the sheet dismisses only after success.
6. If the send fails, confirm the retry CTA and failure message appear; retry must reuse the same message ID and must not duplicate a committed message.
7. Repeat in a support conversation and a normal user-to-user conversation if both are available.
8. Check Arabic RTL, English LTR, VoiceOver label/identifier, Dynamic Type and Reduce Motion.

## Scope protection
- Do not reset, revert, clean or overwrite the existing dirty worktree.
- Do not touch Admin, Pro, Android, Firebase configuration, Cloud Functions, Firestore rules, Storage rules or production data for this client-only patch.
- If the new build still fails, collect the sanitized `[ChatSticker]` send failure domain/code and the exact device timestamp before changing the backend.
