#!/usr/bin/env python3
"""Guard the iOS advertiser-profile -> contextual pet-ad chat contract."""

from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PROFILE = (ROOT / "Pure Pets/MainApp/UserFiles/PPPublicProfileOmegaPreview.swift").read_text()
CELL = (ROOT / "Pure Pets/MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift").read_text()
BRIDGE = (ROOT / "Pure Pets/MainApp/AdsViewer Files/SwiftUI/PPPetAdViewerLegacyBridge.m").read_text()
BRIDGE_HEADER = (ROOT / "Pure Pets/MainApp/AdsViewer Files/SwiftUI/PPPetAdViewerLegacyBridge.h").read_text()
FIREBASE_BRIDGE = (ROOT / "Pure Pets/MainApp/Helpers/PPFirebaseSessionBridge.m").read_text()


def require(condition: bool, message: str) -> None:
    if not condition:
        raise AssertionError(message)


# The reusable pet-ad cell must pass the exact source ad to the public profile.
require(
    "PPPublicUserProfileHostingController(userID: requestedOwnerID, sourceAd: ad)" in CELL,
    "Advertiser navigation must retain its originating PetAd."
)
require(
    "let requestedAdID = ad.adID.trimmingCharacters(in: .whitespacesAndNewlines)" in CELL
    and "currentAd.adID.trimmingCharacters(in: .whitespacesAndNewlines) == requestedAdID" in CELL,
    "Reusable-cell navigation must reject stale or mismatched ad identity."
)

# The profile must use the contextual bridge when it has a source ad.
require("private let sourceAd: PetAd?" in PROFILE, "Profile must retain source-ad context.")
require("ad: self.sourceAd" in PROFILE and "ownerID: self.userID" in PROFILE,
        "Profile contact must forward the owner's identity and exact source-ad context.")
require(
    "let finishChat: @Sendable (Error?) -> Void" in PROFILE,
    "Profile completion must match the Objective-C imported Error? callback."
)
require(
    "self.pp_showMessageError(chatError as NSError)" in PROFILE,
    "Original server errors must reach the existing localized error mapper."
)

# The bridge must bind the context to the actual recipient before and after async work.
launch = BRIDGE.rsplit("+ (void)pp_openChatForUser:", 1)[1].split("+ (void)openOfficialSupportChat", 1)[0]
require(
    "!recipientID.length || (ad && (!adID.length || ![adOwnerID isEqualToString:recipientID]))" in launch
    and "[recipientID isEqualToString:ad.ownerID]" in launch
    and "[adID isEqualToString:ad.adID]" in launch
    and "[recipientID isEqualToString:user.ID]" in launch
    and "[accountID isEqualToString:FIRAuth.auth.currentUser.uid]" in launch,
    "Reject a missing or stale advertiser, account or ad before opening the conversation."
)
require(
    'contextType:ad ? @"pet_ad" : nil' in launch and "contextID:adID" in launch
    and "petAd:ad" in launch and "peerUID:user ? nil : recipientID" in launch,
    "Pass the same verified pet_ad and its recipient to the shared launcher."
)
require(
    launch.count("openChatFromController:") == 1 and "createOrGetChatThreadWithUser:" not in launch
    and "pp_openChatThread:" not in launch,
    "Do not retry a failed contextual chat as an unrestricted direct chat."
)
manager = (ROOT / "Pure Pets/MainApp/NewChats/ChManager.m").read_text()
flow = manager.split("- (void)pp_beginConversationFrom:", 1)[1].split("\n- (void)", 1)[0]
require(
    flow.index("[PPChatOpeningController presentFrom:") < flow.index("getOtherUserModelFromFirestoreWithUID:target")
    and "[target isEqualToString:recipient.ID]" in flow
    and "pp_resolveThreadForUser:recipient contextType:type contextID:identifier" in flow
    and "current:^BOOL{ return [weakOpening isCurrent:token]; }" in flow
    and "[target isEqualToString:thread.otherUser.ID]" in flow
    and "publicChatMessageForError:error" in flow
    and "[chat configureWithChatThread:thread petAdContext:petAd]" in manager,
    "The shared launcher must handle the lookup, preserve ad context and surface the server's public error."
)
ad_store = (ROOT / "Pure Pets/MainApp/AdsViewer Files/SwiftUI/PPPetAdViewerStore.swift").read_text()
services = (ROOT / "Pure Pets/MainApp/PetsServices/PPServiceViewerStore.swift").read_text()
require(
    "NSUserCancelledError" in launch and ".userCancelled" in PROFILE
    and "error.code == .userCancelled" in ad_store and "chatState = .idle" in ad_store
    and ".userCancelled { return }" in services and "owner.id == snapshot.ownerID" in services,
    "Cancellation must not become a tracked contact or an error alert."
)
require(
    "staff conversations must be initiated by an authorized staff member" in FIREBASE_BRIDGE,
    "Preserve the server-owned staff initiation restriction and its specific error."
)
require(
    "openChatForUser:(UserModel *)user\n                    ad:(PetAd *)ad" in BRIDGE_HEADER,
    "Expose the contextual chat bridge to Swift."
)

print("PASS: advertiser chat context, recipient ownership, Error? callback, and staff authorization contract.")
