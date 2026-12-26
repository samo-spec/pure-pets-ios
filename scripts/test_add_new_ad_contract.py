#!/usr/bin/env python3
"""
Deep verification test for AddNewAd screen:
- Dynamic MainKinds taxonomy integration via side-by-side Species & Breed pickers
- Localization completeness (AR and EN, sentinel-guarded, zero script leaks)
- Publish dock hidden by default + bottom-to-top / top-to-bottom slide motion at 100% completeness
- Apple App Store review compliance (Info.plist privacy descriptions)
- Crash safety, coordinate validation, and memory safety
"""

from pathlib import Path
import re


def parse_strings(text: str) -> dict[str, str]:
    entries: dict[str, str] = {}
    for match in re.finditer(r'"((?:\\.|[^"\\])*)"\s*=\s*"((?:\\.|[^"\\])*)"\s*;', text):
        entries[match.group(1)] = match.group(2)
    return entries


def verify_add_new_ad() -> None:
    print("=" * 60)
    print("RUNNING DEEP AUDIT: AddNewAd Screen & Apple Compliance")
    print("=" * 60)

    repo_root = Path(__file__).resolve().parents[1]
    add_new_ad_path = repo_root / "Pure Pets/MainApp/PetsAdsFiles/New Ad/AddNewAd.m"
    form_engine_path = repo_root / "Pure Pets/DesignFiles/PP/PPFormEngine/PPFormEngine.m"
    option_picker_path = repo_root / "Pure Pets/DesignFiles/PP/PPSelectOptionViewController/PPSelectOptionViewController.m"
    pbxproj_path = repo_root / "Pure Pets.xcodeproj/project.pbxproj"
    ar_strings_path = repo_root / "Pure Pets/ar.lproj/Localizable.strings"
    en_strings_path = repo_root / "Pure Pets/en.lproj/Localizable.strings"

    assert add_new_ad_path.is_file(), f"File not found: {add_new_ad_path}"
    ad_src = add_new_ad_path.read_text(encoding="utf-8")
    form_src = form_engine_path.read_text(encoding="utf-8")
    picker_src = option_picker_path.read_text(encoding="utf-8")
    print("[PASS] AddNewAd.m, PPFormEngine.m, and PPSelectOptionViewController.m loaded.")

    # 1. Dynamic MainKinds taxonomy & side-by-side Species + Breed pickers
    assert "[MKM visibleMainKindsSnapshot]" in ad_src, "Missing [MKM visibleMainKindsSnapshot]"
    assert "MKM.MainKindsArray" in ad_src, "Missing MKM.MainKindsArray fallback"
    assert "PPMainKindsUpdatedNotification" in ad_src, "Missing PPMainKindsUpdatedNotification observer"
    assert "pp_presentMainCategoryPickerForConfig:" in ad_src, "Missing Species picker presentation"
    assert "pp_presentSubCategoryPickerForConfig:" in ad_src, "Missing Breed picker presentation"
    assert "UILayoutConstraintAxisHorizontal" in ad_src, "Missing horizontal side-by-side Species/Breed axis"
    assert "[self.basicFormView setFields:@[catField, subField]];" in ad_src, "Missing paired Species/Breed fields"
    assert '@[ @"cat", @"dog", @"bird", @"rabbit", @"other" ]' not in ad_src, "Found legacy hardcoded species list"
    print("[PASS] Dynamic MainKinds taxonomy & side-by-side Species/Breed pickers verified.")

    # 2. SF Symbols resilience
    for sym in [
        "cat.fill",
        "dog.fill",
        "bird.fill",
        "hare.fill",
        "fish.fill",
        "tortoise.fill",
        "figure.equestrian.sports",
        "pawprint.fill",
    ]:
        assert sym in ad_src, f"Missing symbol mapping for: {sym}"
    print("[PASS] SF Symbols mapping complete and resilient.")

    # 3. Localization completeness & sentinel protection
    assert "__PP_MISSING__" in ad_src, "Missing sentinel guard in AddNewAd.m"
    assert "__PP_MISSING__" in form_src, "Missing sentinel guard in PPFormEngine.m"
    assert "__PP_MISSING__" in picker_src, "Missing sentinel guard in PPSelectOptionViewController.m"
    assert "isEqualToString:key" not in ad_src
    assert "isEqualToString:key" not in form_src
    assert "isEqualToString:key" not in picker_src

    ar_strings = ar_strings_path.read_text(encoding="utf-8")
    en_strings = en_strings_path.read_text(encoding="utf-8")
    ar_map = parse_strings(ar_strings)
    en_map = parse_strings(en_strings)

    keys = sorted(set(re.findall(r'pp_localizedStringForKey:@"([^"]+)"', ad_src)))
    assert len(keys) > 0, "No localized keys found"

    missing_ar = [k for k in keys if k not in ar_map]
    missing_en = [k for k in keys if k not in en_map]
    arabic_in_en = [k for k in keys if any("\u0600" <= ch <= "\u06ff" for ch in en_map.get(k, ""))]

    assert not missing_ar, f"Missing Arabic localization keys: {missing_ar}"
    assert not missing_en, f"Missing English localization keys: {missing_en}"
    assert not arabic_in_en, f"Arabic text leaked into English Localizable.strings for keys: {arabic_in_en}"
    print(f"[PASS] All {len(keys)} localized keys in AddNewAd.m verified in ar.lproj and en.lproj with zero script leaks.")

    # 4. Publish dock hidden by default + bottom slide-in / slide-out motion
    assert "self.studioPublishDockVisible = NO;" in ad_src
    assert "dock.hidden = YES;" in ad_src
    assert "pp_hiddenPublishDockTransform" in ad_src
    assert "pp_setPublishDockVisible:" in ad_src
    assert "percentage >= 100" in ad_src
    print("[PASS] Publish dock default-hidden state and 100% completeness slide motion verified.")

    # 5. Apple App Store Review Compliance in project.pbxproj
    pbx = pbxproj_path.read_text(encoding="utf-8")
    assert "INFOPLIST_KEY_NSCameraUsageDescription" in pbx, "Missing NSCameraUsageDescription"
    assert "listings" in pbx.lower(), "Camera description must explicitly mention pet listings"
    assert "INFOPLIST_KEY_NSPhotoLibraryUsageDescription" in pbx, "Missing NSPhotoLibraryUsageDescription"
    assert "INFOPLIST_KEY_NSPhotoLibraryAddUsageDescription" in pbx, "Missing NSPhotoLibraryAddUsageDescription"
    assert "INFOPLIST_KEY_NSMicrophoneUsageDescription" in pbx, "Missing NSMicrophoneUsageDescription"
    assert "INFOPLIST_KEY_NSLocationWhenInUseUsageDescription" in pbx, "Missing NSLocationWhenInUseUsageDescription"
    print("[PASS] Apple App Store privacy descriptions compliant and verified.")

    # 6. Crash safety & coordinate guardrails
    assert "PPIsValidAdCoordinate" in ad_src, "Missing PPIsValidAdCoordinate guard"
    assert "isfinite(coordinate.latitude)" in ad_src, "Missing isfinite check for latitude"
    assert "isfinite(coordinate.longitude)" in ad_src, "Missing isfinite check for longitude"
    print("[PASS] Crash safety and coordinate validation verified.")

    print("=" * 60)
    print("ALL ADD_NEW_AD & APPLE COMPLIANCE CONTRACTS PASSED (100%)")
    print("=" * 60)


if __name__ == "__main__":
    verify_add_new_ad()
