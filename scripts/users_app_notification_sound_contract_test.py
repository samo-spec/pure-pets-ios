#!/usr/bin/env python3
"""Static contract test for Pure Pets Users iOS dynamic Firebase Storage notification sound."""

import plistlib
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PBX = ROOT / "Pure Pets.xcodeproj" / "project.pbxproj"
NSE_DIR = ROOT / "UserNotificationService"
NSE_SRC = NSE_DIR / "NotificationService.m"
NSE_PLIST = NSE_DIR / "Info.plist"
NSE_ENT = NSE_DIR / "UserNotificationService.entitlements"
APP_ENT_DEBUG = ROOT / "Pure Pets" / "Pure Pets.entitlements"
APP_ENT_RELEASE = ROOT / "Pure Pets" / "Pure Pets Release.entitlements"
FALLBACK_CAF = ROOT / "Pure Pets" / "Resources" / "user-notification.caf"

EXPECTED_APP_GROUP = "group.com.PB.Pure-Bird.notifications"
EXPECTED_PATH = "/v0/b/pure-pets-49199.firebasestorage.app/o/app-audios%2Fusersapp-sound.mp3"


def assert_contains(text: str, needle: str, label: str) -> None:
    if needle not in text:
        raise AssertionError(f"Missing expected {label}: {needle!r}")


def main() -> None:
    for path in (PBX, NSE_SRC, NSE_PLIST, NSE_ENT, APP_ENT_DEBUG, APP_ENT_RELEASE, FALLBACK_CAF):
        if not path.is_file():
            raise AssertionError(f"Missing required artifact: {path}")

    # 1. All plist/pbxproj files must pass plutil -lint.
    subprocess.run(
        [
            "plutil",
            "-lint",
            str(PBX),
            str(NSE_PLIST),
            str(NSE_ENT),
            str(APP_ENT_DEBUG),
            str(APP_ENT_RELEASE),
        ],
        check=True,
        stdout=subprocess.DEVNULL,
    )

    # 2. Fallback CAF asset must be a valid CAF file under 8 MB.
    caf_bytes = FALLBACK_CAF.read_bytes()
    if len(caf_bytes) < 44 or len(caf_bytes) > 8 * 1024 * 1024:
        raise AssertionError(f"Fallback CAF size out of range: {len(caf_bytes)}")
    if caf_bytes[:4] != b"caff":
        raise AssertionError("Fallback sound must be a Core Audio Format (.caf) file")

    # 3. Exact App Group parity across Debug app, Release app, and NSE entitlements.
    for ent_path in (APP_ENT_DEBUG, APP_ENT_RELEASE, NSE_ENT):
        plist = plistlib.loads(ent_path.read_bytes())
        groups = plist.get("com.apple.security.application-groups", [])
        if EXPECTED_APP_GROUP not in groups:
            raise AssertionError(f"{ent_path} missing App Group {EXPECTED_APP_GROUP}")

    # 4. NSE Info.plist extension point & principal class.
    nse_info = plistlib.loads(NSE_PLIST.read_bytes())
    ext = nse_info.get("NSExtension", {})
    if ext.get("NSExtensionPointIdentifier") != "com.apple.usernotifications.service":
        raise AssertionError("Unexpected NSExtensionPointIdentifier")
    if ext.get("NSExtensionPrincipalClass") != "UserNotificationService":
        raise AssertionError("Unexpected NSExtensionPrincipalClass")

    # 5. NotificationService.m security, caching, transcoding, and fallback invariants.
    src = NSE_SRC.read_text(encoding="utf-8")
    for needle, label in [
        (EXPECTED_APP_GROUP, "App Group constant"),
        (EXPECTED_PATH, "pinned Storage sound path"),
        ('PPUserFallbackSound = @"user-notification.caf"', "fallback CAF constant"),
        ('@"https"', "HTTPS scheme enforcement"),
        ('@"firebasestorage.googleapis.com"', "pinned Storage host"),
        ('parts.user || parts.password || parts.port || parts.fragment', "URL component rejection"),
        ('query.count != 3', "exact 3-query-param validation"),
        ('willPerformHTTPRedirection', "HTTP redirect delegate"),
        ('completionHandler(nil);', "HTTP redirect blocking"),
        ('NSURLSessionConfiguration.ephemeralSessionConfiguration', "ephemeral download session"),
        ('NSURLRequestReloadIgnoringLocalCacheData', "no-cache request policy"),
        ('![info[@"targetApp"] isEqual:@"user_ios"] || ![info[@"schemaVersion"] isEqual:@"2"]', "V2 targetApp gate"),
        ('info[@"userAppSoundGeneration"]', "generation field read"),
        ('info[@"userAppSoundURL"]', "sound URL field read"),
        ('ExtAudioFileOpenURL', "AudioToolbox streaming decoder"),
        ('kAudioFileCAFType', "CAF output format"),
        ('kAudioFormatLinearPCM', "Linear PCM transcode format"),
        ('PPIsPlayableCAF', "CAF playback validator"),
        ('usersapp_sound_%@.caf', "generation-pinned cache filename"),
        ('NSFileProtectionCompleteUntilFirstUserAuthentication', "background-safe file protection"),
        ('serviceExtensionTimeWillExpire', "timeout fallback handler"),
    ]:
        assert_contains(src, needle, label)

    # 6. Xcode project wiring.
    pbx = PBX.read_text(encoding="utf-8")
    for needle, label in [
        ('name = UserNotificationService;', "NSE target"),
        ('productType = "com.apple.product-type.app-extension";', "NSE productType"),
        ('PRODUCT_BUNDLE_IDENTIFIER = "com.PB.Pure-Bird.UserNotificationService";', "NSE bundle identifier"),
        ('CODE_SIGN_ENTITLEMENTS = UserNotificationService/UserNotificationService.entitlements;', "NSE entitlements path"),
        ('INFOPLIST_FILE = UserNotificationService/Info.plist;', "NSE Info.plist path"),
        ('name = "Embed App Extensions";', "Embed App Extensions copy phase"),
        ('UserNotificationService.appex in Embed App Extensions', "embedded appex build file"),
        ('CodeSignOnCopy', "CodeSignOnCopy attribute"),
        ('user-notification.caf in Resources', "fallback CAF resource"),
    ]:
        assert_contains(pbx, needle, label)

    # Verify Embed App Extensions runs for Debug & Release (runOnlyForDeploymentPostprocessing = 0).
    embed_idx = pbx.index('/* Embed App Extensions */ = {')
    embed_block = pbx[embed_idx : pbx.index("};", embed_idx)]
    assert_contains(embed_block, "dstSubfolderSpec = 13;", "PlugIns subfolder spec")
    assert_contains(embed_block, "runOnlyForDeploymentPostprocessing = 0;", "Debug+Release embedding")

    print("Users iOS dynamic notification sound contract test passed")


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print(f"FAILED: {exc}", file=sys.stderr)
        sys.exit(1)
