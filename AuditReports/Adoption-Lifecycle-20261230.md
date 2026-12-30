# Adoption applications · iOS and Firebase · 30 December 2026

## What changed for customers

Open **Adoption → My adoption applications** or use the same entry in Account or Community. The list covers sent applications. **My Community Activity** still contains received applications and other community records. Opening the pet’s listing is no longer a prerequisite to reach the case.

**التبنّي ← طلبات التبنّي الخاصة بي**. يمكن فتح القائمة نفسها من الحساب أو مجتمع بيور بيتس. تظل الطلبات الواردة ضمن «نشاطي في المجتمع». أرسل الإجابات المطلوبة من نموذج الأسئلة، واستخدم المحادثة الخاصة للتنسيق. أكّد الاستلام فقط بعد تسلّم الأليف فعليًا.

The organization path is **Manage Adoption → Listings → View applications** for one pet, or **Applications** for the team queue. A formal reply belongs to its request. Chat remains private to the authorized pair. The owner or manager records physical release. Only the selected recipient confirms receipt. Support can handle a disputed release.

## Findings and acceptance checks

| Audit | Before | Implementation | Verification boundary |
|---|---|---|---|
| AD-01 | Buried Community route | Direct routes in Adoption, Account and Community, compact and regular widths | Source checks. Test iPad, RTL, Dynamic Type and VoiceOver on device |
| AD-02 | Public pet disappears after reservation | Applicant-owned detail independent of listing visibility. Unavailable discovery offers a route back | Emulator checks ownership and selection. Check navigation on device |
| AD-03 | Reapplying led to instructions | Existing records open authorized detail before public eligibility checks. Draft form still validates policy and listing version | Source checks and emulator. Check return from a saved draft |
| AD-04 | Message alert opened case only | Verify recipient, case, organization, current conversation and read boundary before consuming alert | Source checks and V2 records. Live delivery unverified |
| AD-05 | Combined 50-record cap | Dedicated sent query, 24 per request, timestamp and document boundary, deduplicated continuation | Emulator with tied timestamps and moved boundary. Earlier backend exposes limited recent activity |
| AD-06 | Silent competing outcomes | Managed selection, reopening and completion enqueue version-checked notification pages | Emulator with superseded and retried work. No production send |
| AD-07 | Generic updates | Bilingual action-specific messages for customer and organization | Emulator and source. Check any deployed template overrides |
| AD-08 | Private and formal replies were unclear | Separate unread indication, formal answers CTA, private-message entry, latest answers and timeline | Source and emulator. Check actual conversation on paired test accounts |
| AD-09 | Stale list after return | Refresh the selected summary on return, refresh on foreground and support pull to refresh. No new always-on listener | Source review. Open list receives no guaranteed live update without refresh |
| AD-10 | No per-listing review | Organization-scoped queue, listed-case ID validation, access revocation and return to listings | Source and emulator. Requires active composite index |
| AD-11 | Personal cases could use stale actions or events | Reject out-of-stage cancellation and answers, hide unavailable cases’ actions and show most recent events | Emulator. Personal owner completion and managed two-party completion remain distinct |
| AD-12 | Pro cold-start notification could be lost | Retain addressed inbox reference until account recovery, then revalidate it | Source review. Cold-start delivery needs device testing |

## Rollout and rollback

1. Review the single adoptionApplications index addition and wait for readiness before enabling the scoped Pro query. Avoid removing other indexes.
2. Release V2 event recovery, notification outbox processing and reconciliation before enabling new producers. Infra exports are `recoverNotificationEventsV2`, `processCommunityNotificationOutbox` and `reconcileCommunityNotificationOutbox`.
3. Release communityBrowse, transitionAdoptionApplication and chatMessageCommand together. No direct Firestore writes from the apps, new rules or data migration.
4. Verify the two roles on controlled accounts. Check a draft, duplicate submit, private reservation, follow-up, late answer, chat, changing reviewer, rejection, pickup reschedule, disputed release, confirmation, receipt and optional import. Exercise sign-out and offline reconnect at each step.
5. If reverting, stop new producers first and keep readers, issued receipts, existing case records and outbox consumers intact until queued work drains. Keep the index. Never undo a real-world handover through a data rollback.

## Evidence

This change is local. Production has not been queried or deployed by the implementation team. No test applications, messages, selections or receipt confirmations were sent to production. Emulator results use isolated fixtures. An install and process launch do not demonstrate on-screen behavior.

### Source anchors

Line numbers refer to this local working tree, including its pre-existing edits.

| Local repo | Entry points |
|---|---|
| Pure Pets Users IOS | `AdoptPetListScreen.swift` L288 and L1418, `PPUserMenuScreen.swift` L1326, `PPAdoptionApplications.swift` L144, L227 and L410 |
| Pure Pets Users IOS | `PPCommunityService.swift` L548 and L564, `PPCommunityScreens.swift` L6796, L8142 and L8294 |
| Pure Pets Pro IOS | `PPOrganizationWorkspace.swift` L195, L655 and L709, `PPOrganizationCase.swift` L170 and L393 |
| Pure Pets Infra | `functions/organizationAdoptionRead.js` L86 and L177, `functions/communityRead.js` L374, `functions/organizationAdoptionChat.js` L23 |
| Pure Pets Infra | `functions/organizationAdoptionCase.js` L207, `functions/communityNotificationOutbox.js` L302 and L310, `functions/organizationAdoptionDomain.js` L113 |

### Local evidence

- Users source checks passed for the tracker (5), Community (12), adoption answers (4), adoption presentation (5), Community on Home (3), discovery (9), listing availability and favorites. My Ads passed 13 checks. The outdated comparison assertion now verifies both indexed comparison columns in both layouts and explicit self-exclusion.
- Pro passed all 9 adoption source check groups. Order notification routing, session routing and notification back navigation checks passed.
- Both apps passed localization property-list validation. The Users project file passed property-list validation. Scoped whitespace checks passed in all three repositories.
- Infra passed the isolated managed journey, 20 personal tests and 19 related domain and notification checks under Node 22.24.0. Fixtures covered 55 records with tied timestamps, updating an earlier cursor, unread promotion and revocation, role changes, conflicting decisions, stale commands, calendar validity, handover, receipt and V2 event replay. The tests used simulated subscription and payment fixtures. Network push transport was disabled.
- Independent source review caught the access-loss cache, chat ordering, moving page boundary and applicant-facing status issues. The implementation includes corresponding changes. No external quality score was assigned.
- Two pre-existing source expectations remain red. Users `notifications_in_app_lifecycle_contract_test.py` expects unconditional foreground notification suppression and conflicts with existing Notification Center and fallback behavior. Pro `pro_v10_inbox_delivery_contract_test.cjs` expects a direct support lookup and conflicts with the existing support callable. Neither unrelated behavior was changed.

### Paired device evidence

Both final Debug builds installed and launched on SAM iPhone on 30 December 2026, with exit code 0 from each approved wrapper. UI automation, signed-in mutation, production push delivery and external certification were outside these runs.

| App | Result | Local build log |
|---|---|---|
| Pro | Initial compile, install and launch passed | `/Volumes/XCodeTemp/PurePetsCLI/Logs/ios-pro-20261230-223622.log` |
| Users | Initial compile passed. Device transfer timed out at 180 seconds | `/Volumes/XCodeTemp/PurePetsCLI/Logs/ios-users-20261230-224150.log` |
| Pro | Final pagination changes compiled, installed and launched | `/Volumes/XCodeTemp/PurePetsCLI/Logs/ios-pro-20261230-225016.log` |
| Users | Final pagination and status changes compiled, installed and launched | `/Volumes/XCodeTemp/PurePetsCLI/Logs/ios-users-20261230-225600.log` |

### Revisions and integrity

The changes remain local to the working trees. The following base commits and SHA-256 hashes identify the audited sources without incorporating unrelated work into a commit.

#### Pure Pets Users IOS · abe5eeec15f05e8501bd11c4abdb061e41223551

- `Pure Pets/MainApp/AdoptPet/PPAdoptionApplications.swift` — `d3647133ff724c71925efa7ff6fe835481969c9d959bc1a34917fd7427f6acf6`
- `Pure Pets/MainApp/AdoptPet/PPCommunityScreens.swift` — `a529e56ccbf8603c35d2c7039fb94f616cf8cfd577632c3f2a86677cac747870`
- `Pure Pets/MainApp/AdoptPet/PPCommunityService.swift` — `d3a3ecb718e677f4fd3bb4aae625f1472f439fcdd8721716d28f8e869763a74c`
- `Pure Pets/MainApp/AdoptPet/AdoptPetListScreen.swift` — `0834a7ec7a6ed278f888680dd21b6a1a74610e0f5696a0a8e0b053a3d6c8d09f`
- `Pure Pets/MainApp/AdoptPet/AdoptPetDetailsScreen.swift` — `7751df93b87514954fafcca573b665af6180897e7332b00b4b654a7913892a8d`
- `Pure Pets/MainApp/AdoptPet/AdoptPetSwiftUIStore.swift` — `fd989eefc5a7f1a5493008eb4c2faf9388a1e001fe736822ecd719467d27d5a0`
- `Pure Pets/MainApp/AdoptPet/AdoptPetsHostingControllers.swift` — `ce0ade9f8ba3e69c82da3717e09d92c8af15aa6ad9fc0683ab87106287e89e87`
- `Pure Pets/MainApp/UserFiles/PPUserMenuScreen.swift` — `bff26c19ab58205d1755e71aa2eadd7eb9cba0fc6048618569f390284371ae4b`
- `Pure Pets/MainApp/UserFiles/PPUserMenuViewController.m` — `acbbe412ebc2bea56724a1d7f61095edcdc37e11a3da6c062e417662bf1dc57e`
- `Pure Pets.xcodeproj/project.pbxproj` — `83411523914d30462652ee23d3a735a7f54ee68f0519b068458a182a8f340113`
- `Pure Pets/SceneDelegate.m` — `62765e286d7df240468ba42156aaef352df221cbd26f8f00cc7833423c642904`
- `Pure Pets/MainApp/ModrenAppVC/Helpers/NotificationsHub/PPNotificationsInboxStore.swift` — `0cce260d4fa7fd83ee1acd8d869a9d6f4d916ead7530c1068d1353695676711f`
- `scripts/adoption_tracker_contract_test.py` — `2be8be7b7a89a5ed85c1bb1f92f38ac1520c29c0470526cba558c351f141776c`
- `scripts/apex_adoption_unified_deck_test.py` — `6b68c43ac8015bc120f1489641fdcd4fb9041e9600b7fd7753689e1b857e5fd9`
- `Pure Pets/ar.lproj/Localizable.strings` — `cbe190b2f45ab0b04c8a5955b394598bbe3450bf4f5450143b9887343b6408d1`
- `Pure Pets/en.lproj/Localizable.strings` — `fb7591e8e03fa9cbdc93983ac2db3e96f5e46e81db2949fb4016dde6227dd663`

#### Pure Pets Pro IOS · 0fa3f38b475f5222aa424380bd58d29d702fe559

- `PurePetsPro.xcodeproj/project.pbxproj` — `480a34998c4f4cf54f2590a1d752333c9bdb580e09a8ed8d90ecd0b60e21335d`
- `PurePetsPro/AdminCore/AdoptSection/PPAdoptProApplicationsView.swift` — `ba77bd375b849e94fbbad9fb607c20b42cb382199f8c2bae24b2fc672dfe9416`
- `PurePetsPro/AdminCore/AdoptSection/PPOrganizationCase.swift` — `a0db0e221fab90569884dd0354ba8ac44c51536f9b028ccd58aee98966640831`
- `PurePetsPro/AdminCore/AdoptSection/PPOrganizationWorkspace.swift` — `5cc7411bc0efbbc424e0a2ddad8735c210843798381c5e8549e6cd4287e4ee24`
- `PurePetsPro/AppDelegate.m` — `5acf4a16f28817566a10fcbfb80eaace08c7b52397ca872fdc47e0a49b992796`
- `PurePetsPro/MarketSection/PPProviderInventoryQuantityPad.swift` — `9dab67fc0327a25c1db726dbb873183839be334d791c21d24dffe1cde7691bcb`
- `PurePetsPro/MarketSection/PPProviderMarketInventoryReinventionView.swift` — `d62665fb741e31508868e6a7ad5a552d1d270d281e7c88a6f0aa49f816f7b7d8`
- `PurePetsPro/NotificationsSection/NotificationManager+Targets.h` — `70773e45fb9d95aab8cf5e33e870cb838d788ff1e7be31c36672cb6a261bb541`
- `PurePetsPro/NotificationsSection/NotificationManager+Targets.m` — `1144db8e53cc5521724d349a2a338758b2164b3806c05db3e0b830e0f03f7eb6`
- `PurePetsPro/NotificationsSection/NotificationManager.m` — `41c9c58ed0ed1b78dc8d1d80e61776894455b5af1fe1dd482aaf31388ab0f294`
- `PurePetsPro/SceneDelegate.m` — `a8234198ad54ebc566d49a68e676174a390df59620235e03617f56596dfd44e2`
- `PurePetsPro/ar.lproj/Localizable.strings` — `f041a25727792db0826243251c326f3279a78c610ba5b55241f943ce0ed557d0`
- `PurePetsPro/en.lproj/Localizable.strings` — `8f6dd51141e90859d2c8635192bfd5f437e9e6a768178cb27195b09f0b749200`
- `scripts/pro_organization_adoption_contract_test.cjs` — `d0671ca1549ed377d37c6cfb7e876b5b814cd5f17cbac8a2dafb010efad2313d`

#### Pure Pets Infra · dde0961cb8ed233bafa59f6945c3ada6b07502ff

- `firestore/indexes.json` — `de284527f059ad3a7526565412d69a48d7c6d8a4f286fc55dbb140ada0063dac`
- `functions/communityAdoption.js` — `8fe46583833748d908a89c2094593d9918b5bab3b6d22fcd5994aa985ca34033`
- `functions/communityNotificationOutbox.js` — `f34955cd60c3910f01c65d57bc2342437b7c09aa9b99b161d765eb76b7f9ae01`
- `functions/communityRead.js` — `3de6de328d8a1faf45674c1abaa3c35650ecec2aff34a22e3be8f788fd8b13c9`
- `functions/notificationsV2/notificationEvents.js` — `da4b3641c0cb5dbaad6b306c157f405223298dd7586bc96bc0ba5e28a177a766`
- `functions/organizationAdoptionCase.js` — `ee79b0e77b3a7fd3199660dae34e9e9b39eac293a43b61f4f3bc4a7e9276cd23`
- `functions/organizationAdoptionChat.js` — `86342670dc7152c17da66bd76aca1767910bcf4f898fe0c5d3ebfd0f1275de03`
- `functions/organizationAdoptionDomain.js` — `c61372d1e30859ee93654fb4054ded722a483c37c67c24df8b76d1fb02817fae`
- `functions/organizationAdoptionRead.js` — `4dec1f609183ad0847a0d321c99da5b60387697a7fc211e6a1ed2bdfad8c8a1f`
- `functions/tests/communityAdoption.emulator.test.js` — `96deb8ba004c9e9b3c66f20d068ad8472e1021fcd6dd812708ca9a7fe2f0033a`
- `functions/tests/organizationAdoption.emulator.test.js` — `dba24915ad344ca11cb289dabb5faeafd65db6e73d7a0020611688a1345427ff`
