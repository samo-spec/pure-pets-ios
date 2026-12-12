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
require("ad: sourceAd" in PROFILE, "Profile contact must forward source-ad context.")
require(
    "let finishChat: @Sendable (Error?) -> Void" in PROFILE,
    "Profile completion must match the Objective-C imported Error? callback."
)
require(
    "self.pp_showMessageError(chatError as NSError)" in PROFILE,
    "Original server errors must reach the existing localized error mapper."
)

# The bridge must bind the context to the actual recipient and send it to the server.
require(
    "adOwnerID.length == 0 || recipientID.length == 0 || ![adOwnerID isEqualToString:recipientID]" in BRIDGE,
    "Reject an ad whose owner does not match the conversation recipient."
)
require(
    'contextType:(ad.adID.length > 0 ? @"pet_ad" : nil)' in BRIDGE
    and "contextID:(ad.adID.length > 0 ? ad.adID : nil)" in BRIDGE,
    "Send verified pet_ad context to chatMessageCommand."
)
require(
    BRIDGE.count("createOrGetChatThreadWithUser:resolvedUser") == 1,
    "Do not retry a failed contextual chat as an unrestricted direct chat."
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
