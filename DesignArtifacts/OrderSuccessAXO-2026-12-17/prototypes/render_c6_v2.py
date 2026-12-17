#!/usr/bin/env python3
"""Render refined C6-v2 (Atelier Confirmation Sanctuary) after Visual Lab pixel critique."""
import subprocess
from pathlib import Path
from PIL import Image

ROOT = Path("/Users/mohammedahmed/Desktop/PurePets/PurePetsProjects/Pure Pets Users IOS")
ART = ROOT / "DesignArtifacts/OrderSuccessAXO-2026-12-17/prototypes"
FONTS = ROOT / "Pure Pets/Resources"
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"

# Import shared assets from render_prototypes
import sys
sys.path.insert(0, str(ART))
import render_prototypes as rp

# Add Dark accentText (#E05A7E from PurePets-DesignSystem.swift line 173)
rp.THEMES["light"]["accentText"] = "#CB2654"
rp.THEMES["dark"]["accentText"] = "#E05A7E"

def build_c6_v2(t, s, copied=False, paid=False, ax5=False):
    pay_copy = s["payPaid"] if paid else s["payCod"]
    pay_pill = s["paidPill"] if paid else s["codPill"]
    pay_icon = rp.SVG_CARD if paid else rp.SVG_CASH
    pay_tint = t["success"] if paid else t["accentText"]
    pay_soft = t["successSoft"] if paid else t["primarySoft"]
    copy_bg = t["successSoft"] if copied else t["primarySoft"]
    copy_fg = t["success"] if copied else t["accentText"]
    copy_border = t["successBorder"] if copied else t["primaryBorder"]
    copy_icon = rp.SVG_CHECK if copied else rp.SVG_COPY
    copy_text = s["copied"] if copied else s["copy"]
    align_lead = "right" if s["dir"] == "rtl" else "left"

    return f"""
    <!-- Open Atmospheric Rose-Porcelain Wash -->
    <div style="position:absolute;top:0;left:0;right:0;height:242px;background:{t['roseHero']};pointer-events:none;"></div>
    <div style="flex:1;padding:6px 20px 10px;display:flex;flex-direction:column;gap:12px;position:relative;z-index:2;overflow:hidden;">
      <!-- Sculpted Medallion + Editorial Confirmation Crown -->
      <div style="display:flex;flex-direction:column;align-items:center;text-align:center;gap:4px;padding-top:2px;">
        {rp.emblem_svg(t, size=76 if not ax5 else 60, show_paw=True)}
        <div style="font-size:{'1.58em' if not ax5 else '1.22em'};font-weight:900;line-height:1.12;color:{t['text']};margin-top:4px;">{s['title']}</div>
        <div style="font-size:{'0.95em' if not ax5 else '0.86em'};color:{t['textSec']};line-height:1.3;">{s['subtitle']}</div>
      </div>

      <!-- Unified Authoritative Order Receipt Card -->
      <div style="background:{t['card']};border:1px solid {t['border']};border-radius:22px;box-shadow:{t['shadow']};overflow:hidden;display:flex;flex-direction:column;">
        <!-- Tap-Anywhere Reference Strip (Flush-Leading Alignment Fix C) -->
        <div style="padding:13px 16px 12px;display:flex;align-items:center;justify-content:space-between;gap:10px;">
          <div style="min-width:0;flex:1;text-align:{align_lead};">
            <div style="font-size:0.78em;font-weight:700;color:{t['textSec']};">{s['refLabel']}</div>
            <div style="text-align:{align_lead};margin-top:2px;">
              <span class="ltr-code" style="font-size:{'1.14em' if not ax5 else '0.96em'};font-weight:800;color:{t['text']};display:inline-block;">PP-261217-VAPBBK</span>
            </div>
          </div>
          <div style="padding:8px 13px;min-height:40px;border-radius:13px;background:{copy_bg};border:1px solid {copy_border};color:{copy_fg};font-weight:700;font-size:0.86em;display:flex;align-items:center;gap:5px;flex-shrink:0;">
            {copy_icon}<span>{copy_text}</span>
          </div>
        </div>

        <!-- Crisp Single-Line Confirmed Ledger Strip (Fix B) -->
        <div style="margin:0 14px;padding:9px 12px;border-radius:13px;background:{t['porcelain']};display:flex;align-items:center;justify-content:space-between;gap:8px;">
          <div style="display:flex;align-items:center;gap:6px;min-width:0;">
            <span style="font-size:0.84em;font-weight:700;color:{t['textSec']};">{s['totalLabel']}</span>
            <span style="font-size:0.78em;color:{t['textSec']};opacity:0.85;">· {s['itemsBadge']}</span>
          </div>
          <span class="ltr-code" style="font-size:0.98em;font-weight:800;color:{t['text']};white-space:nowrap;">245.00 QAR</span>
        </div>

        <!-- Payment Truth Row (with semantic pill integrated on header line + Fix D Dark contrast) -->
        <div style="padding:12px 16px 14px;display:flex;align-items:center;gap:11px;">
          <div style="width:40px;height:40px;border-radius:13px;background:{pay_soft};border:1px solid {t['borderSoft']};color:{pay_tint};display:flex;align-items:center;justify-content:center;flex-shrink:0;">{pay_icon}</div>
          <div style="flex:1;min-width:0;">
            <div style="display:flex;align-items:center;justify-content:space-between;gap:8px;flex-wrap:wrap;">
              <span style="font-size:0.78em;font-weight:700;color:{t['textSec']};">{s['payLabel']}</span>
              <span style="font-size:0.74em;font-weight:700;color:{pay_tint};background:{pay_soft};padding:2px 8px;border-radius:999px;">{pay_pill}</span>
            </div>
            <div style="font-size:0.90em;line-height:1.34;color:{t['text']};margin-top:2px;">{pay_copy}</div>
          </div>
        </div>
      </div>

      <!-- Pixel-Locked Architectural Journey Card (Fix A: Stacked Header for EN+AR) -->
      <div style="background:{t['card']};border:1px solid {t['border']};border-radius:22px;padding:14px 14px 12px;box-shadow:{t['shadow']};display:flex;flex-direction:column;gap:9px;">
        <div style="display:flex;flex-direction:column;gap:2px;padding:0 4px;">
          <div style="font-size:1.10em;font-weight:800;color:{t['text']};line-height:1.18;">{s['nextTitle']}</div>
          <div style="font-size:0.82em;color:{t['textSec']};line-height:1.28;">{s['nextSub']}</div>
        </div>
        {rp.fixed_rail_journey(t, s, compact=True)}
        <div style="background:{t['porcelain']};border-radius:12px;padding:8px 11px;display:flex;align-items:center;gap:7px;font-size:0.79em;color:{t['textSec']};line-height:1.3;">
          <span style="flex-shrink:0;">{rp.SVG_INFO}</span><span>{s['hint']}</span>
        </div>
      </div>
    </div>
    {rp.dock_buttons(t, s, stacked_secondary=ax5)}
    """

JOBS = [
    ("C6-v2-ar-light", lambda: rp.wrap_page(build_c6_v2(rp.THEMES["light"], rp.STRINGS["ar"]), rp.THEMES["light"], "ar", 1.0, "C6v2 · AR Light")),
    ("C6-v2-ar-dark", lambda: rp.wrap_page(build_c6_v2(rp.THEMES["dark"], rp.STRINGS["ar"]), rp.THEMES["dark"], "ar", 1.0, "C6v2 · AR Dark")),
    ("C6-v2-en-light-paid", lambda: rp.wrap_page(build_c6_v2(rp.THEMES["light"], rp.STRINGS["en"], paid=True), rp.THEMES["light"], "en", 1.0, "C6v2 · EN Paid")),
    ("C6-v2-ar-copied", lambda: rp.wrap_page(build_c6_v2(rp.THEMES["light"], rp.STRINGS["ar"], copied=True), rp.THEMES["light"], "ar", 1.0, "C6v2 · Copied")),
]

for name, fn in JOBS:
    html_path = ART / f"{name}.html"
    raw_path = ART / f"{name}.raw.png"
    png_path = ART / f"{name}.png"
    html_path.write_text(fn(), encoding="utf-8")
    subprocess.run([
        CHROME,
        "--headless=new",
        "--no-sandbox",
        "--disable-gpu",
        "--disable-dev-shm-usage",
        "--no-first-run",
        "--no-default-browser-check",
        "--user-data-dir=/tmp/chrome-axo-profile",
        "--hide-scrollbars",
        "--window-size=520,900",
        "--force-device-scale-factor=2",
        f"--screenshot={raw_path}",
        f"file://{html_path}",
    ], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    with Image.open(raw_path) as im:
        im.crop((0, 0, 786, 1704)).save(png_path)
    raw_path.unlink(missing_ok=True)
    print(f"Rendered {png_path.name}")
