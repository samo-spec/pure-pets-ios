#!/usr/bin/env python3
"""Static contract checks for Peekaboo loading artwork across Pure Pets Users iOS."""
from pathlib import Path
import json

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "Pure Pets" / "Assets.xcassets" / "Peekaboo"
LOADING = ROOT / "Pure Pets" / "Shared" / "Components" / "PPPeekabooLoading.swift"
REMOTE = ROOT / "Pure Pets" / "Shared" / "Components" / "AppRemoteImage.swift"
TESTS = ROOT / "Pure PetsTests" / "PPPeekabooLoadingTests.swift"
PBX = ROOT / "Pure Pets.xcodeproj" / "project.pbxproj"

REQUIRED_COLORSETS = [
    "PPPeekabooAvatarBase.colorset",
    "PPPeekabooInitial.colorset",
    "PPPeekabooSill.colorset",
    "PPPeekabooSky.colorset",
    "PPPeekabooSun.colorset",
]
REQUIRED_IMAGESETS = [
    "PPPeekabooButterfly.imageset",
    "PPPeekabooPet.imageset",
    "PPPeekabooPhoto.imageset",
    "PPPeekabooSticker.imageset",
    "PPPeekabooUser.imageset",
]

for name in REQUIRED_COLORSETS:
    contents = ASSETS / name / "Contents.json"
    assert contents.is_file(), f"Missing colorset: {contents}"
    data = json.loads(contents.read_text(encoding="utf-8"))
    assert len(data.get("colors", [])) >= 2, f"Expected light+dark colors in {name}"

for name in REQUIRED_IMAGESETS:
    contents = ASSETS / name / "Contents.json"
    assert contents.is_file(), f"Missing imageset: {contents}"
    data = json.loads(contents.read_text(encoding="utf-8"))
    for entry in data.get("images", []):
        img = ASSETS / name / entry["filename"]
        assert img.is_file() and img.stat().st_size > 0, f"Missing image file: {img}"

loading_src = LOADING.read_text(encoding="utf-8")
assert 'Text("Loading")' not in loading_src, "Loading accessibility label must be localized via Language.get"
assert 'Language.get("Loading"' in loading_src
assert '@objc(PPPeekabooAvatarView)' in loading_src
assert '@objc(setName:)' in loading_src
assert '@objc(PPPeekabooPhotoLoadingView)' in loading_src
assert '@objc(PPPeekabooPetLoadingView)' in loading_src
assert '@objc(PPPeekabooStickerLoadingView)' in loading_src
assert 'accessibilityReduceMotion' in loading_src
assert 'UIAccessibility.isReduceMotionEnabled' in loading_src
assert 'PPPeekabooPolicy' in loading_src
assert 'var showsLoadingIndicator: Bool = true' in loading_src

adopt_list_src = (ROOT / "Pure Pets/MainApp/AdoptPet/AdoptPetListScreen.swift").read_text(encoding="utf-8")
adopt_detail_src = (ROOT / "Pure Pets/MainApp/AdoptPet/AdoptPetDetailsScreen.swift").read_text(encoding="utf-8")
pet_ad_img_src = (ROOT / "Pure Pets/MainApp/AdsViewer Files/SwiftUI/PPPetAdRemoteImageView.swift").read_text(encoding="utf-8")
assert "usesPeekabooFailurePlaceholder: true" in adopt_list_src, "Adopt list media view must show Peekaboo placeholder when remote image loading fails"
assert "PPPeekabooMedia(kind: .photo, showsLoadingIndicator: false)" in adopt_list_src
assert "PPPeekabooMedia(kind: .photo, showsLoadingIndicator: false)" in adopt_detail_src, "Adopt detail media view must show Peekaboo placeholder when remote image loading fails"
assert "usesPeekabooFailurePlaceholder" in pet_ad_img_src and "PPPeekabooMedia(kind: .photo, showsLoadingIndicator: false)" in pet_ad_img_src

remote_src = REMOTE.read_text(encoding="utf-8")
assert 'PPPeekabooMedia(kind: .photo)' in remote_src, "AppRemoteImage default loading placeholder must use Peekaboo"

pbx_src = PBX.read_text(encoding="utf-8")
assert 'PPPeekabooLoading.swift' in pbx_src
assert 'PPPeekabooLoadingTests.swift' in pbx_src
assert TESTS.is_file()

for rel in [
    "Pure Pets/MainApp/AdoptPet/PPCommunityScreens.swift",
    "Pure Pets/MainApp/AdoptPet/AdoptPetListScreen.swift",
    "Pure Pets/MainApp/AdoptPet/AdoptPetDetailsScreen.swift",
    "Pure Pets/MainApp/AdoptPet/AddAdoptPetScreen.swift",
    "Pure Pets/MainApp/Accessories/AccessFiles/PPProviderProfileHero.swift",
    "Pure Pets/MainApp/Accessories/AccessFiles/PPAccessoryViewerMedia.swift",
    "Pure Pets/MainApp/Accessories/AccessFiles/PPAccessoryViewerComponents.swift",
    "Pure Pets/MainApp/Accessories/AccessFiles/PPSellerProfileSwiftUI.swift",
    "Pure Pets/MainApp/Accessories/AccessFiles/PPProviderCompaniesSwiftUI.swift",
    "Pure Pets/MainApp/PAYMENTS/CartAndOrdersFiles/PPPurchasedItemsSurfaceView.swift",
    "Pure Pets/MainApp/PAYMENTS/CartAndOrdersFiles/PPOrderHistorySurfaceView.swift",
    "Pure Pets/MainApp/PAYMENTS/CartAndOrdersFiles/PPOrderDetailsMissionControlViews.swift",
    "Pure Pets/MainApp/PetsServices/PPServiceViewerScreen.swift",
    "Pure Pets/MainApp/PetsServices/PPServiceViewerComponents.swift",
    "Pure Pets/MainApp/Banners/PromoCarousel/Swift/PPPromoRemoteImage.swift",
    "Pure Pets/MainApp/AdsViewer Files/SwiftUI/PPPetAdRemoteImageView.swift",
    "Pure Pets/MainApp/AdsViewer Files/SwiftUI/PPPetAdContactCard.swift",
    "Pure Pets/MainApp/AdsViewer Files/SwiftUI/PPPetAdHeroGallery.swift",
    "Pure Pets/MainApp/UserFiles/PPMyAdsNextGenView.swift",
    "Pure Pets/MainApp/UserFiles/ProfileVC.m",
    "Pure Pets/MainApp/ModrenAppVC/SwiftUIHome/Views/PPHomeZoneComponents.swift",
    "Pure Pets/MainApp/ModrenAppVC/PetCare/PPVetViewerScreen.swift",
    "Pure Pets/MainApp/ModrenAppVC/PetCare/PPVetCardView.swift",
    "Pure Pets/MainApp/ModrenAppVC/PetCare/PPMedicineViewerScreen.swift",
    "Pure Pets/MainApp/ModrenAppVC/PPDataView/PPMarketplaceFilterSheets.swift",
    "Pure Pets/MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift",
    "Pure Pets/MainApp/ModrenAppVC/HomeCells/PPMainKindsCell.swift",
    "Pure Pets/MainApp/ModrenAppVC/HomeCells/MainKindsCellV2.swift",
    "Pure Pets/MainApp/ModrenAppVC/Helpers/PPImageLoaderManager.m",
    "Pure Pets/MainApp/NewChats/ChCells/ChCell.m",
    "Pure Pets/MainApp/ModrenAppVC/Helpers/Stories/PPStoryCollectionViewCell.m",
    "Pure Pets/MainApp/ModrenAppVC/Helpers/Stories/PPStoryPlayerViewController.m",
]:
    text = (ROOT / rel).read_text(encoding="utf-8")
    assert ("PPPeekaboo" in text) or ("setAvatarOnImageView:" in text) or ("avatarName:" in text) or ("fallbackInitials:" in text), f"Missing Peekaboo wiring in {rel}"

print("PASS Users iOS Peekaboo contract test (all assets, policies, UIKit bridge, tests, and 31 wired surfaces).")
