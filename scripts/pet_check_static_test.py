#!/usr/bin/env python3
"""Static cross-file checks for Pet Check. No native app or network required."""
from collections import Counter
import json
from pathlib import Path
import re
import unittest

APP = Path(__file__).resolve().parents[1] / "Pure Pets"
MAIN = APP / "MainApp"
DETAIL = MAIN / "Accessories" / "AccessFiles"


def viewer(suffix):
    return (DETAIL / ("PPAccessoryViewer" + suffix)).read_text(encoding="utf-8")


def between(text, start, end):
    return text.split(start, 1)[1].split(end, 1)[0]


class PetCheckContracts(unittest.TestCase):
    def test_translations_and_format_arguments(self):
        swift = "\n".join(f.read_text() for f in DETAIL.glob("PPAccessoryViewer*.swift"))
        required = set(re.findall(r'"(pet_check_\w+)"', swift))
        self.assertTrue({"pet_check_species", "pet_check_inquiry", "pet_check_subtotal"} <= required)
        formats = {}
        for locale in ("ar", "en"):
            table = (APP / (locale + ".lproj") / "Localizable.strings").read_text(encoding="utf-8")
            rows = re.findall(r'^\s*"(pet_check_\w+)"\s*=\s*"(.+)"\s*;', table, re.M)
            self.assertEqual(Counter(name for name, _ in rows), Counter(required), locale)
            formats[locale] = {}
            for name, value in rows:
                self.assertTrue(value.strip(), name)
                formats[locale][name] = sorted(re.findall(r"%(?:\d+\$)?[@dfsu]", value))
        self.assertEqual(formats["ar"], formats["en"])
        self.assertEqual(formats["en"]["pet_check_species"], ["%@"])
        for key in ("pet_check_inquiry", "pet_check_subtotal"):
            self.assertEqual(formats["en"][key], ["%1$@", "%2$@"])

    def test_category_and_catalog_artwork(self):
        bridge = between(viewer("LegacyBridge.m"), "petCheckKindForAccessory:", "categoryNameForAccessory:")
        self.assertIn("accessory.isAllCategories || accessory.petMainCategoryIDs.count > 1", bridge)
        self.assertIn("kind.ID != kindID", bridge)
        models = viewer("Models.swift")
        fit = between(models, "var petCheckQuestion:", "var petCheckArtworkURL:")
        self.assertIn('"pet_check_generic"', fit)
        assets = set(re.findall(r'return "(PetCheckRabbit|homeHero\w+)"', fit))
        self.assertIn("PetCheckRabbit", assets)
        catalog = APP / "Assets.xcassets"
        available = {d.stem for d in catalog.rglob("*.imageset")}
        self.assertFalse(assets - available, assets - available)
        rabbit = catalog / "PetCheckRabbit.imageset"
        entries = json.loads((rabbit / "Contents.json").read_text())["images"]
        files = [rabbit / entry["filename"] for entry in entries if "filename" in entry]
        self.assertTrue(files)
        for image in files:
            png = image.read_bytes()
            self.assertEqual(png[:8], b"\x89PNG\r\n\x1a\n")
            self.assertIn(png[25], (4, 6), "Expected transparent artwork")

    def test_compare_needs_a_real_photo_and_video(self):
        check = between(viewer("Models.swift"), "var comparisonAvailable:", "\n    }")
        self.assertIn("!$0.isVideo && $0.imageURL != nil", check)
        self.assertIn("$0.isVideo && $0.videoURL != nil", check)
        self.assertRegex(check, r"\}\s*&&\s*media.contains")
        self.assertIn("if snapshot.comparisonAvailable, let video", viewer("Components.swift"))
        sheet = viewer("Media.swift").split("struct PPAccessoryInquirySheet:", 1)[1]
        self.assertIn("media.indices.contains(panel.selectedIndex)", sheet)
        self.assertIn("PPMediaItem.from(accessoryMedia: snapshot.media)", sheet)

    def test_draft_identity_and_length_before_handoff(self):
        screen = viewer("Screen.swift")
        self.assertIn("onDismiss: finishInquiry", screen)
        handoff = between(viewer("Store.swift"), "func continuePetInquiry(", "func chatWithOwner()")
        for guard in ("draft.utf16.count <= 4000", "accountID == PPAccessoryViewerLegacyBridge.currentUserID()",
                      "owner.user.id == sellerID", "accessory.accessoryID == productID",
                      "PPAccessoryViewerLegacyBridge.isSignedIn()"):
            self.assertLess(handoff.index(guard), handoff.index("inquiryDraft: draft"))
        bridge = between(viewer("LegacyBridge.m"), "NSString *question = PPAccessoryBridgeTrimmedString(draft)",
                         "+ (void)openSupportFromViewController:")
        self.assertIn("initialInquiryDraft:question", bridge)
        check = between(bridge, "BOOL (^canPresent)(void)", "};")
        for guard in ("[accountID isEqualToString:[self currentUserID]]",
                      "[accountID isEqualToString:FIRAuth.auth.currentUser.uid]",
                      "[sellerID isEqualToString:accessory.ownerID]",
                      "[sellerID isEqualToString:owner.ID]",
                      "[productID isEqualToString:accessory.accessoryID]",
                      "[self isChatAllowedForUser:owner]"):
            self.assertIn(guard, check)
        self.assertEqual(bridge.count("canPresent:canPresent"), 2)
        self.assertIn("openChatFromController:presenter", bridge)
        self.assertIn("accessory:accessory", bridge)
        self.assertIn("inquiryDraft:draft ? question : nil", bridge)
        self.assertNotIn("createOrGetChatThreadWithUser:", bridge)

    def test_chat_composer_prefill_is_unsent(self):
        chat = (MAIN / "NewChats/SwiftUI/PPMessagingScreen.swift").read_text()
        manager = (MAIN / "NewChats/ChManager.m").read_text()
        self.assertIn("configureWithChatThread:thread accessoryContext:accessory inquiryDraft:draft", manager)
        self.assertIn("@objc(configureWithChatThread:accessoryContext:inquiryDraft:)", chat)
        prefill = between(chat, "if !isSupport, let accessoryContext,", "if let supportInquiryDraft {")
        self.assertIn("composer.message.isEmpty", prefill)
        self.assertIn("!composer.hasReply", prefill)
        self.assertIn("composer.message = draft", prefill)
        self.assertNotRegex(prefill, r"\bsend\w*\(")


if __name__ == "__main__":
    unittest.main()
