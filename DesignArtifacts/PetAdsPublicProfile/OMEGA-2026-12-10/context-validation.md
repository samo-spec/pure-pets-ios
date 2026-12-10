# APEX OMEGA — Context Validation

## Verified facts

- The task is native iOS and the active source owner is `PPUniversalCellRenderer`.
- The current product provider header already supplies the intended visual pattern: avatar, identity, secondary role label, divider and profile-entry tap target.
- Pet ads are explicitly excluded from the current product provider gate, and their owner row currently occupies a different outer-card position.
- The intended enabled pet-ad behavior is therefore a conditional relocation/recomposition of owner identity, not a global Universal Cell redesign.
- Both preference gates must be true and the model must be a real `PetAd`; a broad `isAdvertisementViewModel` test is insufficient because that includes used accessories and other contexts.
- The advertiser UID must come from `PetAd.ownerID`.
- Public identity must be read directly from `PublicUserProfiles`. The existing generic other-user fetch may read private `UsersCol` for signed-in sessions and is not appropriate for this screen.
- Public profile fields are maintained by `pp_publicProfilePayloadForUID:fields:fallbackUser:` and `pp_syncPublicProfileForUID:fields:completion:`.
- `PublicUserProfiles` is publicly readable; owner writes are restricted to the matching UID in the checked rules.
- Pet-ad detail navigation already has a canonical bridge: `PPPetAdViewerLegacyBridge.openPetAd(_:from:)`.
- Existing public ad query and post-filter policy live in `PetAdManager.m`.
- The current project uses explicit Xcode file references; a new Swift source requires a minimal PBX file/build/group insertion.
- Xcode and a physical iPhone 13 Pro Max are available for build and runtime capture.

## Data and performance constraint

The checked Firestore index manifest contains no ownerID + status/isApproved/visibility composite index. The implementation must not introduce a new index or deploy backend changes. The owner-scoped public query may be attempted only if it is supported; on missing-index failure, fall back to the existing public catalogue query and filter by ownerID after the public visibility policy has been applied. This is safe but can be more expensive for large public catalogues, so the limitation must be recorded and measured.

## Not verified yet

- Actual visual prototype renders.
- Full app build after changes.
- Runtime navigation and public profile data on the physical iPhone.
- VoiceOver task completion, Reduce Motion interruption and Instruments performance profile.
- Independent reviewer attestation. No independent-agent lane is available; APEX uses a sequential fallback and must not claim independent review.
