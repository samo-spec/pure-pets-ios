#!/usr/bin/env python3
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CELL = (ROOT / "Pure Pets/MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift").read_text()
HELPER = (ROOT / "Pure Pets/MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellHelper.m").read_text()
USER_H = (ROOT / "Pure Pets/MainApp/UserFiles/UsesHelpers/UserManager.h").read_text()
USER_M = (ROOT / "Pure Pets/MainApp/UserFiles/UsesHelpers/UserManager.m").read_text()
AD_H = (ROOT / "Pure Pets/MainApp/PetsAdsFiles/PetAdManager.h").read_text()
AD_M = (ROOT / "Pure Pets/MainApp/PetsAdsFiles/PetAdManager.m").read_text()
PROFILE = (ROOT / "Pure Pets/MainApp/UserFiles/PPPublicProfileOmegaPreview.swift").read_text()
BRIDGE_H = (ROOT / "Pure Pets/MainApp/AdsViewer Files/SwiftUI/PPPetAdViewerLegacyBridge.h").read_text()
BRIDGE_M = (ROOT / "Pure Pets/MainApp/AdsViewer Files/SwiftUI/PPPetAdViewerLegacyBridge.m").read_text()
EN = (ROOT / "Pure Pets/en.lproj/Localizable.strings").read_text()
AR = (ROOT / "Pure Pets/ar.lproj/Localizable.strings").read_text()

checks = []
def check(name, condition, detail):
    checks.append((name, bool(condition), detail))

check("both-provider-settings-required", "showProductProviders && userShowProductProviders && petAdAdvertiser != nil" in CELL,
      "Advertiser header requires both the admin and user preference gates.")
check("real-pet-ad-and-advertisement-context", "store.context.isAdvertisement" in CELL and "as? PetAd" in CELL,
      "The new header is restricted to real PetAd models in advertisement contexts.")
check("valid-owner-id", 'uid.lowercased() != "unknown"' in CELL,
      "Missing/unknown owner IDs do not create an identity entry.")
check("header-inside-universal-card", CELL.count("if showsCardIdentityEntry {\n                cardIdentityEntryRow") == 2,
      "Both intrinsic and fixed discovery layouts insert the identity row inside the card above media.")
check("legacy-owner-row-preserved-when-disabled", "if store.showsOwnerRow && !showsCardIdentityEntry" in CELL,
      "When either preference is off, the original owner row branch remains active and layout geometry is not identity-adjusted.")
check("product-provider-storefront-route-preserved", "private func openProductProviderProfile()" in CELL and "PPProviderStorefrontProductsViewController" in CELL,
      "Product cards retain their existing storefront route.")
check("pet-ad-profile-route", "PPPublicUserProfileHostingController(userID: requestedOwnerID, sourceAd: ad)" in CELL,
      "Pet-ad advertiser tap opens the dedicated public profile viewer.")
check("public-only-card-owner-fetch", "fetchPublicProfileWithUID:uid" in HELPER and "isKindOfClass:PetAd.class" in HELPER,
      "PetAd owner identity is resolved from the public projection, not the general other-user model fetch.")
check("public-profile-collection-only", 'collectionWithPath:@"PublicUserProfiles"' in USER_M and "fetchPublicProfileWithUID" in USER_M,
      "The dedicated profile method reads PublicUserProfiles directly.")
method = USER_M.split("- (void)fetchPublicProfileWithUID:", 1)[1].split("- (BOOL)isUserLoggedIn", 1)[0]
check("public-profile-no-private-fallback", 'collectionWithPath:@"UsersCol"' not in method,
      "Public identity retrieval never falls back to UsersCol.")
check("public-profile-allowlist-only", all(k in method for k in ['@"uid"', '@"displayName"', '@"about"', '@"avatarURL"', '@"countryName"', '@"countryID"']) and
      all(k not in method for k in ['@"UserEmail"', '@"MobileNo"', '@"Addresses"', '@"permissions"', '@"claims"', '@"role"']),
      "The returned profile record is restricted to public identity fields.")
check("public-ads-use-existing-public-query", "fetchPublicVisibleAdsForUserID" in AD_M and "PPPublicPetAdsQuery" in AD_M and "PPPubliclyVisibleNonExpiredAds" in AD_M,
      "Profile posts reuse the established public status/approval/visibility/expiry filter.")
check("profile-posts-reuse-universal-card", "PPUniversalCardView(" in PROFILE and "PPUniversalCardModel(" in PROFILE,
      "Public profile posts are rendered with the existing Universal Cell component.")
check("profile-posts-use-canonical-viewer", "PPPetAdViewerLegacyBridge.openPetAd(ad, from: self)" in PROFILE,
      "Opening a profile post uses the canonical pet-ad viewer route.")
check("independent-profile-and-post-states", all(k in PROFILE for k in ["profileLoading", "profileError", "adsLoading", "adsError", "retryProfile", "retryAds"]),
      "Profile and post loading/error/retry states are independent.")
check("stale-callback-guards", "profileRequestID == requestID" in PROFILE and "adsRequestID == requestID" in PROFILE,
      "Late async results cannot overwrite newer requests.")
check("arabic-and-english-strings", all(k in EN and k in AR for k in ["public_profile_title", "public_profile_ads", "public_profile_ads_empty", "public_profile_ads_error", "public_profile_unavailable"]),
      "Public profile states and headings are localized in both languages.")
contact = PROFILE.split("private func pp_messageOwner()", 1)[1].split("private func pp_rateOwner()", 1)[0]
check("message-owner-action-is-wired", "onMessageOwner" in PROFILE and "PPPetAdViewerLegacyBridge.fetchOwner" not in contact
      and "PPPetAdViewerLegacyBridge.openChat" in contact and "ownerID: self.userID" in contact
      and "peerUID:user ? nil : recipientID" in BRIDGE_M and "openChatFromController:" in BRIDGE_M,
      "Message Owner sends the authenticated recipient to the shared opening screen before fetching a profile.")
check("message-owner-has-loading-and-error-recovery", all(item in contact for item in [
      "guard !store.isStartingOwnerChat", "setOwnerChatLoading(true)", "setOwnerChatLoading(false)",
      ".userCancelled", "self.pp_showMessageError(chatError as NSError)"]),
      "Prevent repeated taps, clear progress on completion and distinguish cancellation from an error.")
check("owner-actions-require-authentication", "pp_performAuthenticatedAction" in PROFILE and "PPPetAdViewerLegacyBridge.presentSignIn" in PROFILE,
      "Message and rating actions recover through the existing sign-in flow.")
check("no-add-owner-or-follow-feature-added", "add owner" not in PROFILE.lower() and "follow owner" not in PROFILE.lower(),
      "The clarified request adds rating only, not owner saving or following.")
check("rate-owner-uses-existing-eligibility-contract", 'httpsCallable(\"getProviderReviewEligibility\")' in PROFILE and 'data[\"eligible\"]' in PROFILE,
      "Rate Owner checks the existing verified-purchase eligibility contract before opening the rating sheet.")
check("rate-owner-uses-existing-submit-contract", 'httpsCallable(\"submitProviderReview\")' in PROFILE and '\"providerID\": userID' in PROFILE and 'payload[\"verifiedPurchase\"] as? Bool == true' in PROFILE,
      "Rate Owner submits only through the existing audited marketplace review callable and verifies its purchase receipt.")
check("rating-summary-is-server-derived", 'httpsCallable(\"getProviderReviewSummaries\")' in PROFILE and "providerReviewCount" in PROFILE,
      "The public profile displays only server-derived review aggregates.")
check("rating-sheet-has-update-and-loading-states", all(k in PROFILE for k in ["showsRatingSheet", "hasExistingOwnerReview", "isSubmittingOwnerReview", "selectedRating"]),
      "Rating UI supports existing-review updates, selection and submission progress.")
check("owner-actions-exclude-self", "isOwnProfile" in PROFILE and "!store.isOwnProfile" in PROFILE,
      "Message and rate actions are hidden for the current user's own public profile.")
check("owner-actions-and-rating-copy-localized", all(k in EN and k in AR for k in ["public_profile_owner_title", "public_profile_message_owner", "public_profile_rate_owner", "public_profile_rating_purchase_required", "public_profile_rating_submit", "public_profile_rating_comment"]),
      "Owner actions and verified-purchase rating states are localized in Arabic and English.")
check("official-store-identity-uses-canonical-support-account", "uid == ChatThreadModel.purePetsOfficialSupportUserID()" in PROFILE and "userID == ChatThreadModel.purePetsOfficialSupportUserID()" in PROFILE,
      "Only the canonical Pure Pets support account receives the official-store identity treatment.")
check("official-store-name-is-bilingual-and-uses-brand-logo", all(k in PROFILE for k in ['Text("متجر بيور بتس")', 'Text("Pure Pets Store")', 'Image("newlogo")']),
      "The official profile shows both requested store names and the existing Pure Pets logo asset.")
check("official-store-hides-review-and-uses-useful-support-information", "if !identity.isOfficialStore" in PROFILE and "if !profile.isOfficialStore && store.ratingSummaryLoaded" not in PROFILE and "if !profile.isOfficialStore {" in PROFILE and all(k in PROFILE for k in ["public_profile_official_account", "public_profile_official_support"]),
      "Official-store profiles skip review summaries and the rating action, replacing them with official-account and in-app support information.")
check("official-store-contact-uses-the-canonical-support-chat", "PPPetAdViewerLegacyBridge.openOfficialSupportChat(from: self)" in PROFILE and "NS_SWIFT_NAME(openOfficialSupportChat(from:))" in BRIDGE_H and "[ChManager.sharedManager openSupportChatFromController:viewController]" in BRIDGE_M,
      "Contact the store opens the existing official support conversation rather than a staff-user direct chat.")
check("official-store-copy-is-localized-in-arabic-and-english", all(k in EN and k in AR for k in ["public_profile_store_title", "public_profile_official_store_role", "public_profile_official_store_description", "public_profile_official_account", "public_profile_official_support", "public_profile_contact_store"]),
      "Store identity, official status, support details and contact action have Arabic and English copy.")

for name, passed, detail in checks:
    print(f"{'PASS' if passed else 'FAIL'} | {name} | {detail}")
print(f"RESULT: {sum(p for _,p,_ in checks)}/{len(checks)} passed")
raise SystemExit(0 if all(p for _,p,_ in checks) else 1)
