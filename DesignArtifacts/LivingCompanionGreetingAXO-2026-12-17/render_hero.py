#!/usr/bin/env python3
"""Render Living Companion Hero AXIOM prototypes (Baseline vs G1 vs G3, Light/Dark/EN)."""
import subprocess
from pathlib import Path
from PIL import Image

ROOT = Path("/Users/mohammedahmed/Desktop/PurePets/PurePetsProjects/Pure Pets Users IOS")
ART = ROOT / "DesignArtifacts/LivingCompanionGreetingAXO-2026-12-17"
FONTS = ROOT / "Pure Pets/Resources"
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
ART.mkdir(parents=True, exist_ok=True)

FONT_CSS = f"""
@font-face {{ font-family:'Beiruti'; src:url('file://{FONTS}/Beiruti-Regular.ttf') format('truetype'); font-weight:400; }}
@font-face {{ font-family:'Beiruti'; src:url('file://{FONTS}/Beiruti-Medium.ttf') format('truetype'); font-weight:500; }}
@font-face {{ font-family:'Beiruti'; src:url('file://{FONTS}/Beiruti-Bold.ttf') format('truetype'); font-weight:700; }}
@font-face {{ font-family:'Beiruti'; src:url('file://{FONTS}/Beiruti-Black.ttf') format('truetype'); font-weight:900; }}
"""

THEMES = {
    "light": {
        "canvas": "#F8F8F9", "surface": "#FFFFFF", "secSurface": "#F7F1ED",
        "border": "#EEDDE3", "text": "#2A1D21", "textSec": "#75666B",
        "accent": "#CB2654", "accentSoft": "rgba(203,38,84,0.10)",
        "burgundy": "linear-gradient(255deg, #831736 0%, #A21D43 52%, #B5204B 100%)",
        "careSoft": "rgba(71,146,156,0.12)", "care": "#47929C",
        "shopSoft": "rgba(209,74,97,0.12)", "shop": "#D14A61",
    },
    "dark": {
        "canvas": "#0E0B0C", "surface": "#171214", "secSurface": "#2B2024",
        "border": "#3B2D32", "text": "#FFF8FA", "textSec": "#C2B4B9",
        "accent": "#E05A7E", "accentSoft": "rgba(224,90,126,0.16)",
        "burgundy": "linear-gradient(255deg, #7E1634 0%, #9E1C41 52%, #B11F49 100%)",
        "careSoft": "rgba(100,170,176,0.18)", "care": "#64AAB0",
        "shopSoft": "rgba(223,106,125,0.18)", "shop": "#DF6A7D",
    }
}

SVG_MOON = '<svg viewBox="0 0 24 24" width="17" height="17" fill="currentColor"><path d="M21 12.8A9 9 0 1 1 11.2 3a7 7 0 0 0 9.8 9.8z"/></svg>'
SVG_SEARCH = '<svg viewBox="0 0 24 24" width="28" height="28" fill="none" stroke="#fff" stroke-width="2.2" stroke-linecap="round"><circle cx="11" cy="11" r="7"/><path d="M20 20l-3.6-3.6"/></svg>'
SVG_ARROW_RTL = '<svg viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="#fff" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="M19 12H5"/><path d="M11 6l-6 6 6 6"/></svg>'
SVG_ARROW_LTR = '<svg viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="#fff" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="M5 12h14"/><path d="M13 6l6 6-6 6"/></svg>'
SVG_PAW = '<svg viewBox="0 0 24 24" width="16" height="16" fill="currentColor"><circle cx="6.5" cy="9" r="2"/><circle cx="11" cy="6.2" r="2"/><circle cx="15.8" cy="7.5" r="2"/><circle cx="18.6" cy="11.5" r="1.8"/><path d="M12 11.2c-3.1 0-5.4 2.5-5.4 5 0 1.8 1.4 3 3.2 2.7 1.1-.2 1.6-.3 2.2-.3s1.1.1 2.2.3c1.8.3 3.2-.9 3.2-2.7 0-2.5-2.3-5-5.4-5z"/></svg>'

def render_card(mode, theme_name, lang="ar"):
    t = THEMES[theme_name]
    rtl = (lang == "ar")
    direction = "rtl" if rtl else "ltr"
    arrow = SVG_ARROW_RTL if rtl else SVG_ARROW_LTR
    radius = "12px" if mode == "baseline" else "20px"

    greet_title = ("مساء الخير" if rtl else "Good evening") if mode != "g1_signed" else ("مساء الخير، محمد" if rtl else "Good evening, Mohammed")
    greet_sub = ("أهلاً بك في بيور بيتس" if rtl else "Welcome to Pure Pets") if mode != "g1_signed" else ("سعداء بوجودك في بيور بيتس" if rtl else "Glad to have you on Pure Pets")

    if mode == "baseline":
        header_html = ""
        top_pad = "12px"
    elif mode in ("g1", "g1_signed"):
        header_html = f"""
        <div style="display:flex;align-items:center;gap:10px;padding:12px 16px 8px;">
          <div style="width:34px;height:34px;border-radius:17px;background:{t['accentSoft']};color:{t['accent']};display:flex;align-items:center;justify-content:center;flex-shrink:0;">{SVG_MOON}</div>
          <div style="display:flex;flex-direction:column;gap:1px;min-width:0;flex:1;">
            <div style="font-size:18px;font-weight:700;line-height:1.15;color:{t['text']};">{greet_title}</div>
            <div style="font-size:14px;font-weight:500;line-height:1.25;color:{t['textSec']};">{greet_sub}</div>
          </div>
        </div>
        """
        top_pad = "2px"
    else:  # g3
        header_html = f"""
        <div style="display:flex;align-items:center;justify-content:space-between;gap:10px;padding:13px 16px 8px;">
          <div style="display:flex;flex-direction:column;gap:1px;min-width:0;flex:1;">
            <div style="font-size:19px;font-weight:700;line-height:1.15;color:{t['text']};">{greet_title}</div>
            <div style="font-size:14px;font-weight:500;line-height:1.25;color:{t['textSec']};">{greet_sub}</div>
          </div>
          <div style="width:32px;height:32px;border-radius:16px;background:{t['accentSoft']};color:{t['accent']};display:flex;align-items:center;justify-content:center;flex-shrink:0;opacity:0.88;">{SVG_PAW}</div>
        </div>
        """
        top_pad = "2px"

    h_title = "ماذا يحتاج رفيقك؟" if rtl else "What does your pet need?"
    h_sub = "ابحث في بيور بيتس" if rtl else "Search Pure Pets"
    scope = "تتصفّح الآن: كل الحيوانات" if rtl else "Browsing now: All pets"
    d1, d2, d3 = ("المتاجر", "الخدمات", "المستلزمات") if rtl else ("Stores", "Services", "Supplies")

    return f"""<!DOCTYPE html>
<html dir="ltr"><head><meta charset="utf-8"/><style>
{FONT_CSS}
*{{box-sizing:border-box;margin:0;padding:0;}}
html,body{{width:520px;height:420px;background:{t['canvas']};font-family:'Beiruti',-apple-system,sans-serif;-webkit-font-smoothing:antialiased;}}
.wrap{{position:fixed;top:0;left:0;width:393px;padding:18px 16px;direction:{direction};background:{t['canvas']};}}
</style></head><body>
<div class="wrap">
  <div style="background:{t['surface']};border:1px solid {t['border']};border-radius:20px;overflow:hidden;box-shadow:0 4px 16px rgba(0,0,0,0.04);">
    {header_html}
    <div style="padding:{top_pad} 12px 0;">
      <div style="background:{t['burgundy']};border-radius:{radius};padding:14px 16px;color:#fff;display:flex;align-items:center;justify-content:space-between;gap:12px;position:relative;overflow:hidden;border:1px solid rgba(255,255,255,0.22);">
        <div style="display:flex;flex-direction:column;gap:5px;flex:1;min-width:0;z-index:2;">
          <div style="font-size:23px;font-weight:800;line-height:1.15;">{h_title}</div>
          <div style="font-size:15px;opacity:0.92;">{h_sub}</div>
          <div style="display:flex;align-items:center;gap:6px;font-size:16px;font-weight:700;margin-top:4px;"><span>{h_sub}</span>{arrow}</div>
        </div>
        <div style="width:62px;height:62px;border-radius:31px;background:rgba(255,255,255,0.13);border:1px solid rgba(255,255,255,0.28);display:flex;align-items:center;justify-content:center;flex-shrink:0;position:relative;z-index:2;">
          <div style="position:absolute;width:136px;height:136px;border-radius:68px;border:1.2px solid rgba(255,255,255,0.26);background:rgba(255,255,255,0.06);"></div>
          {SVG_SEARCH}
        </div>
      </div>
    </div>
    <div style="padding:11px 16px 8px;font-size:14px;font-weight:700;color:{t['text']};">{scope}</div>
    <div style="margin:0 12px 10px;background:{t['secSurface']};border-radius:16px;padding:12px 8px;display:grid;grid-template-columns:1fr 1fr 1fr;text-align:center;">
      <div style="display:flex;flex-direction:column;align-items:center;gap:5px;"><div style="width:36px;height:36px;border-radius:18px;background:{t['accentSoft']};color:{t['accent']};display:flex;align-items:center;justify-content:center;">🏪</div><span style="font-size:14px;font-weight:700;color:{t['text']};">{d1}</span></div>
      <div style="display:flex;flex-direction:column;align-items:center;gap:5px;border-inline:1px solid {t['border']};"><div style="width:36px;height:36px;border-radius:18px;background:{t['careSoft']};color:{t['care']};display:flex;align-items:center;justify-content:center;">🩺</div><span style="font-size:14px;font-weight:700;color:{t['text']};">{d2}</span></div>
      <div style="display:flex;flex-direction:column;align-items:center;gap:5px;"><div style="width:36px;height:36px;border-radius:18px;background:{t['shopSoft']};color:{t['shop']};display:flex;align-items:center;justify-content:center;">🧺</div><span style="font-size:14px;font-weight:700;color:{t['text']};">{d3}</span></div>
    </div>
  </div>
</div>
</body></html>"""

JOBS = [
    ("baseline-ar-light", "baseline", "light", "ar"),
    ("G1-leading-glyph-ar-light", "g1", "light", "ar"),
    ("G1-signed-no-pet-ar-dark", "g1_signed", "dark", "ar"),
    ("G3-editorial-ar-light", "g3", "light", "ar"),
    ("G1-en-light", "g1", "light", "en"),
]

for name, mode, theme, lang in JOBS:
    html_p = ART / f"{name}.html"
    raw_p = ART / f"{name}.raw.png"
    png_p = ART / f"{name}.png"
    html_p.write_text(render_card(mode, theme, lang), encoding="utf-8")
    subprocess.run([
        CHROME, "--headless=new", "--no-sandbox", "--disable-gpu", "--disable-dev-shm-usage",
        "--no-first-run", "--no-default-browser-check", "--user-data-dir=/tmp/chrome-axo-hero",
        "--hide-scrollbars", "--window-size=520,420", "--force-device-scale-factor=2",
        f"--screenshot={raw_p}", f"file://{html_p}"
    ], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    with Image.open(raw_p) as im:
        im.crop((0, 0, 786, 760)).save(png_p)
    raw_p.unlink(missing_ok=True)
    print(f"Rendered {png_p.name}")
