#!/usr/bin/env python3
"""AXIOM OMEGA 1.3.0 source contract test for Order Case Details sheet."""
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
SHEETS = ROOT / "Pure Pets/MainApp/PAYMENTS/CartAndOrdersFiles/PPOrderDetailsMissionControlSheets.swift"
EN = ROOT / "Pure Pets/en.lproj/Localizable.strings"
AR = ROOT / "Pure Pets/ar.lproj/Localizable.strings"

source = SHEETS.read_text(encoding="utf-8")
en = EN.read_text(encoding="utf-8")
ar = AR.read_text(encoding="utf-8")

a = source.index("private struct PPOrderCaseStatusStyle")
b = source.index("private struct PPOrderMissionCancellationStage:", a)
case_section = source[a:b]

# 1. Full-width spatial integrity (prevents the collapsed stub-card bug)
assert case_section.count(".frame(maxWidth: .infinity, alignment: .leading)") >= 6
assert "detailsSection(" not in case_section

# 2. Triple-echo suppression (pending status is not repeated as review & resolution)
assert "hasSubstantiveAdminReview" in case_section
assert "hasSubstantiveResolution" in case_section
assert "normalizedSummary(" in case_section

# 3. Semantic Pure Pets token mapping (no hardcoded ppPrimary-only status)
for token in ["Color.ppSuccess", "Color.ppError", "Color.ppWarning", "Color.ppInfo", "Color.ppTextSecondary"]:
    assert token in case_section, f"Missing semantic color token {token}"

# 4. 3-step Case Progress Track + AX5 reflow + RTL-safe reference copy + interactive lightbox + follow-up CTA
for token in [
    "caseProgressTrack",
    "dynamicTypeSize.isAccessibilitySize",
    "copyCaseReference",
    "PPOrderMissionAttachmentLightbox",
    "followUpActionBar",
    "store.chatWithSupport",
    "order_request_timeline_submitted",
    "order_case_timeline_awaiting_update",
]:
    assert token in case_section, f"Missing contract token {token}"

# 5. Bilingual AR/EN key parity
required_keys = [
    "order_case_stage_submitted",
    "order_case_stage_review",
    "order_case_stage_outcome",
    "order_case_guidance_pending_review",
    "order_case_guidance_settlement",
    "order_case_guidance_resolved",
    "order_case_guidance_rejected",
    "order_case_guidance_closed",
    "order_case_copy_reference",
    "order_case_id_copied",
    "order_case_timeline_awaiting_update",
    "order_case_followup_chat",
    "order_case_tap_to_inspect_photo",
]
for key in required_keys:
    assert len(re.findall(r'^"' + re.escape(key) + r'"\s*=', en, re.M)) == 1, ("en", key)
    assert len(re.findall(r'^"' + re.escape(key) + r'"\s*=', ar, re.M)) == 1, ("ar", key)

print("PASS: Order Case Details AXIOM OMEGA source contract (full-width dossier, zero echo, semantic status, AX5/RTL, lightbox, follow-up CTA)")
