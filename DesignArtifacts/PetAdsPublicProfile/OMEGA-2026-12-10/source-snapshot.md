# APEX OMEGA — Source Snapshot

Captured: 2026-12-10
Repository: `Pure Pets Users IOS`
Branch / HEAD: recorded by the live source-snapshot command in this evidence directory.
Working tree: dirty before this mission. Existing edits are user-owned and must be preserved.

## Target source authority

| Source | Responsibility | SHA-256 at inspection |
|---|---|---|
| `Pure Pets/MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift` | Universal Cell renderer, owner row, product provider header, geometry and reuse | `96bfe331f018bc312b38c1075bca3946ba71730538645b9c9e033026dfef24c1` |
| `Pure Pets/MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellHelper.m` | Obj-C bridge, owner profile fetch | `c8a61f7b3f906f52cff72ae4df47f6f01716a46ae5b39a0d02530b48876df63e` |
| `Pure Pets/MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellHelper.h` | SwiftUI bridge API | `2b107ad6adc468e97328b0d509a5c08e9264a6a78a6b12aabea4e13a370b0b7a` |
| `Pure Pets/MainApp/PetsAdsFiles/PetAdManager.m` | Public pet-ad query and visibility filtering | `94d076d9f67027bfd5450ae1d39e7fdf46207621a54450d7f693e134d148db9b` |
| `Pure Pets/MainApp/PetsAdsFiles/PetAdManager.h` | PetAdManager public API | `9e5df4f55fac64f863b161b8eb996d370c231ba7cdfe3604ba79e6f89c770b79` |
| `Pure Pets/MainApp/PetsAdsFiles/PetAd.h` | PetAd model and public owner/content fields | `3695865b3697401f43486cb344cb1ab1157c7e38c734b90c48d70c801f5453ec` |
| `Pure Pets/MainApp/UserFiles/UsesHelpers/UserManager.m` | Public profile projection writer and existing user lookup | `bab72ef970ca1894998298d9c78970a7202667d61569c997d4ca92b507d8a47c` |
| `Pure Pets/MainApp/UserFiles/UsesHelpers/UserModel.h` | Private and public user model fields | `c9ded3079cfded1762c299bcd539269ac9f796e0a06bf80c9d375cff305c220c` |
| `Pure Pets/MainApp/AdsViewer Files/SwiftUI/PPPetAdViewerLegacyBridge.h` | Canonical pet-ad open route | `0ea63a7226a6f7398d16736fab67a55558ecb6d77f6623505f4fcdf43dcc4d55` |
| `Pure Pets/DesignFiles/PP/PPStyles/PPDesignTokens.h` | Native design-token source | `ea00f3c96a225f46e834f2c269abb6d9ec701e15d8606b90b41e27487a2effe9` |
| `Pure Pets.xcodeproj/project.pbxproj` | Xcode target membership | `c6d04d0405318621d4e40c350e73fdfa1611660adfae9a8e0eee6a9f814ab991` |

The full source-hash capture is retained in the mission command log. Hashes must be refreshed after every implementation revision.

## Observed runtime capability

- Xcode 27.2 is installed.
- Connected physical device: iPhone 13 Pro Max, UDID `00008110-00046D640EB8401E`.
- Installed app: `com.PB.Pure-Bird`, version 1.3.3, build 250.
- Physical-device screenshot capture succeeded at 1284 × 2778.
- The captured device image is an environment baseline only; the two user-provided screenshots remain the visual baseline for the target card behavior.

## Existing public data contract

- `PublicUserProfiles/{uid}` has public read access in `Pure Pets Infra/firestore.rules`.
- `UsersCol` is the private user profile collection. It is not a source for the new public viewer.
- The existing public profile projection contains `uid`, `ID`, `UserName`, `displayName`, `FirstName`, `LastName`, `UserAbout`, `UserImageUrl`/photo aliases, `CountryName`, `CountryID`, `CountryIsoCode`, and chat-capability flags.
- Public profile UI is limited to display name, about, avatar and country. It does not render contact, address, permissions, claims, role, admin or private fields.
- `pet_ads` reads are governed by `canReadPetAd(resource.data)`; public queries use `PPPublicPetAdsQuery` and `PPPubliclyVisibleNonExpiredAds`.
- The checked Firestore index manifest has no ownerID + public-status composite index. Do not add or deploy an index as part of this task. Use the existing public query path with a safe fallback if the owner-scoped query reports a missing-index error.

## Existing dirty files

The working tree already contains changes in Universal Cell, the helper bridge, project file, SceneDelegate, AppDelegate, localization, community screens, notifications, pet profiles, and other unrelated features. Those changes are not owned by this mission and must remain intact.
