#!/usr/bin/env python3
"""Source-contract regression checks for advertiser-profile chat routing."""

from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PROFILE = (ROOT / "Pure Pets/MainApp/UserFiles/PPPublicProfileOmegaPreview.swift").read_text()
CELL = (ROOT / "Pure Pets/MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift").read_text()
BRIDGE = (ROOT / "Pure Pets/MainApp/AdsViewer Files/SwiftUI/PPPetAdViewerLegacyBridge.m").read_text()
BRIDGING_HEADER = (ROOT / "Pure Pets/Pure Pets-Bridging-Header.h").read_text()

def require(condition: bool, message: str) -> None:
    if not condition:
        raise AssertionError(message)

require("private let sourceAd: PetAd?" in PROFILE, "Public profile must retain its originating pet-ad context.")
require("sourceAd: PetAd?" in PROFILE, "Public profile must expose a source-ad initializer.")
require("PPPublicUserProfileHostingController(userID: requestedOwnerID, sourceAd: ad)" in CELL,
        "The universal pet-ad advertiser entry must pass the exact source ad.")
require("let requestedAdID = ad.adID.trimmingCharacters(in: .whitespacesAndNewlines)" in CELL,
        "The reusable cell must capture the source ad identity.")
require("currentAd.adID.trimmingCharacters(in: .whitespacesAndNewlines) == requestedAdID" in CELL,
        "The reusable cell must reject stale/reused ad context before navigation.")
require("ad: sourceAd" in PROFILE,
        "Profile messaging must use the contextual chat route when opened from a pet ad.")
require("PPFirebaseSessionBridge.publicChatTitle(for:" in PROFILE,
        "The profile must preserve the server-specific chat error title.")
require("PPFirebaseSessionBridge.publicChatMessage(" in PROFILE,
        "The profile must preserve the server-specific chat error message.")
require("showMessageError(error)" in PROFILE,
        "The original failure must reach the alert instead of being discarded.")
require("if (ad && ad.adID.length == 0)" in BRIDGE,
        "A malformed supplied ad context must fail closed.")
require("adOwnerID.length == 0 || recipientID.length == 0 || ![adOwnerID isEqualToString:recipientID]" in BRIDGE,
        "The bridge must reject an ad that does not belong to the chat recipient.")
require(BRIDGE.count("createOrGetChatThreadWithUser:resolvedUser") == 1,
        "Chat creation must not retry through a context-free direct thread.")
require("directThread" not in BRIDGE,
        "Contextual failures must not fall back to an uncontextual direct conversation.")
require('#import "MainApp/Helpers/PPFirebaseSessionBridge.h"' in BRIDGING_HEADER,
        "Swift must use the canonical Firebase chat-error localization bridge.")

print("PASS: advertiser profile preserves verified pet-ad context, server authorization, error specificity, and fail-closed chat creation.")
