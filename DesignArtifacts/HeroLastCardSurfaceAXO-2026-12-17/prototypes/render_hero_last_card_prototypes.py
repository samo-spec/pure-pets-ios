#!/usr/bin/env python3
"""Render AXIOM OMEGA 1.3.0 prototypes (H1-H6 + multi-state H6) for Hero Last Card."""
import base64
import subprocess
from pathlib import Path
from PIL import Image

ROOT = Path("/Users/mohammedahmed/Desktop/PurePets/PurePetsProjects")
OUT = ROOT / "Pure Pets Users IOS/DesignArtifacts/HeroLastCardSurfaceAXO-2026-12-17/prototypes"
OUT.mkdir(parents=True, exist_ok=True)
FONT_DIR = ROOT / "Pure Pets Users IOS/Pure Pets/Resources"
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"


def font_face_css():
    faces = []
    for fname, weight in [("Beiruti-Regular.ttf", 400), ("Beiruti-Medium.ttf", 500), ("Beiruti-SemiBold.ttf", 600), ("Beiruti-Bold.ttf", 700)]:
        p = FONT_DIR / fname
        if p.exists():
            b64 = base64.b64encode(p.read_bytes()).decode("ascii")
            faces.append(f"@font-face {{ font-family: 'Beiruti'; src: url(data:font/ttf;base64,{b64}) format('truetype'); font-weight: {weight}; font-style: normal; }}")
    return "\n".join(faces)


FONTS_CSS = font_face_css()


def render_html(html: str, png_path: Path, width: int = 393, height: int = 475):
    tmp_html = Path("/tmp/hero_last_card_proto.html")
    raw_png = Path("/tmp/hero_last_card_proto_raw.png")
    tmp_html.write_text(html, encoding="utf-8")
    win_w = max(width + 40, 520)
    win_h = max(height + 40, 520)
    cmd = [
        CHROME,
        "--headless=new",
        "--no-sandbox",
        "--disable-gpu",
        "--disable-dev-shm-usage",
        "--user-data-dir=/tmp/chrome_hero_last_card_axo",
        f"--window-size={win_w},{win_h}",
        "--force-device-scale-factor=2",
        f"--screenshot={raw_png}",
        f"file://{tmp_html}",
    ]
    subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    im = Image.open(raw_png)
    im.crop((0, 0, width * 2, height * 2)).save(png_path)


def icon_svg(kind: str, color: str, size: int = 21) -> str:
    if kind == "stores":
        return f'<svg width="{size}" height="{size}" viewBox="0 0 24 24" fill="none" stroke="{color}" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="m2 7 4.41-4.41A2 2 0 0 1 7.83 2h8.34a2 2 0 0 1 1.42.59L22 7"/><path d="M4 12v8a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-8"/><path d="M15 22v-4a2 2 0 0 0-2-2h-2a2 2 0 0 0-2 2v4"/><path d="M2 7h20"/><path d="M22 7v3a2 2 0 0 1-2 2a2.7 2.7 0 0 1-1.59-.63.7.7 0 0 0-.82 0A2.7 2.7 0 0 1 16 12a2.7 2.7 0 0 1-1.59-.63.7.7 0 0 0-.82 0A2.7 2.7 0 0 1 12 12a2.7 2.7 0 0 1-1.59-.63.7.7 0 0 0-.82 0A2.7 2.7 0 0 1 8 12a2.7 2.7 0 0 1-1.59-.63.7.7 0 0 0-.82 0A2.7 2.7 0 0 1 4 12a2 2 0 0 1-2-2V7"/></svg>'
    if kind == "services":
        return f'<svg width="{size}" height="{size}" viewBox="0 0 24 24" fill="none" stroke="{color}" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="4" width="18" height="16" rx="3"/><path d="M8 10h4M8 14h8"/><path d="M15.5 9.2c.6-.6 1.6-.6 2.1 0 .5.6.5 1.5 0 2.1l-1.1 1.1-1-1.1c-.6-.6-.6-1.5 0-2.1z" fill="{color}" stroke="none"/></svg>'
    if kind == "supplies":
        return f'<svg width="{size}" height="{size}" viewBox="0 0 24 24" fill="none" stroke="{color}" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="m5 11 4-7"/><path d="m19 11-4-7"/><path d="M2 11h20"/><path d="m3.5 11 1.6 7.4a2 2 0 0 0 2 1.6h9.8a2 2 0 0 0 2-1.6l1.7-7.4"/><path d="M9 15v2M12 15v2M15 15v2"/></svg>'
    if kind == "box":
        return f'<svg width="{size}" height="{size}" viewBox="0 0 24 24" fill="none" stroke="{color}" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M21 8a2 2 0 0 0-1-1.73l-7-4a2 2 0 0 0-2 0l-7 4A2 2 0 0 0 3 8v8a2 2 0 0 0 1 1.73l7 4a2 2 0 0 0 2 0l7-4A2 2 0 0 0 21 16Z"/><path d="m3.3 7 8.7 5 8.7-5"/><path d="M12 22V12"/></svg>'
    if kind == "grid":
        return f'<svg width="{size}" height="{size}" viewBox="0 0 24 24" fill="none" stroke="{color}" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="3" width="7" height="7" rx="1.5"/><rect x="14" y="3" width="7" height="7" rx="1.5"/><rect x="3" y="14" width="7" height="7" rx="1.5"/><rect x="14" y="14" width="7" height="7" rx="1.5"/></svg>'
    return ""


def build_html(variant: str, badge: str, locale: str = "ar", dark: bool = False, high_contrast: bool = False):
    is_rtl = locale == "ar"
    dir_str = "rtl" if is_rtl else "ltr"

    # Page & outer hero tokens (untouched context)
    bg = "#0E0B0C" if dark else "#F8F8F9"
    hero_surf = "#171214" if dark else "#FFFFFF"
    hero_border = "rgba(255,248,250,0.48)" if (dark and high_contrast) else ("rgba(42,29,33,0.45)" if high_contrast else ("rgba(59,45,50,0.75)" if dark else "rgba(238,221,227,0.70)"))
    text_primary = "#FFF8FA" if dark else "#2A1D21"
    text_secondary = "#C2B4B9" if dark else "#75666B"
    crimson = "#E05A7E" if dark else "#CB2654"
    care = "#64AAB0" if dark else "#2B6971"
    amber = "#E8B080" if dark else "#9C5729"

    # Upper primary panel (verbatim context from screenshot)
    primary_bg = (
        "linear-gradient(135deg, rgba(224,90,126,0.12) 0%, #21191C 72%)"
        if dark
        else "linear-gradient(135deg, rgba(203,38,84,0.085) 0%, #FFFDFC 68%)"
    )
    primary_border = "rgba(59,45,50,0.45)" if dark else "rgba(203,38,84,0.07)"

    t = (
        {
            "pet": "روكي",
            "kind": "طيور",
            "switch": "تبديل",
            "order_tag": "طلبك · PP-261217-KQFZMD",
            "order_title": "تم إنشاء الطلب",
            "order_sub": "بانتظار تأكيد المتجر.",
            "stage": "المرحلة 1 من 7",
            "track": "تتبّع طلبك ←",
            "browsing": "تتصفّح الآن: طيور",
            "stores": "المتاجر",
            "services": "الخدمات",
            "supplies": "المستلزمات",
        }
        if is_rtl
        else {
            "pet": "Rocky",
            "kind": "Birds",
            "switch": "Switch",
            "order_tag": "Your order · PP-261217-KQFZMD",
            "order_title": "Order created",
            "order_sub": "Waiting for store confirmation.",
            "stage": "Stage 1 of 7",
            "track": "Track order →",
            "browsing": "Browsing now: Birds",
            "stores": "Stores",
            "services": "Services",
            "supplies": "Supplies",
        }
    )

    items = [
        ("stores", t["stores"], crimson, "rgba(203,38,84,0.085)" if not dark else "rgba(224,90,126,0.16)", "rgba(203,38,84,0.22)" if not dark else "rgba(224,90,126,0.34)"),
        ("services", t["services"], care, "rgba(43,105,113,0.085)" if not dark else "rgba(100,170,176,0.16)", "rgba(43,105,113,0.22)" if not dark else "rgba(100,170,176,0.34)"),
        ("supplies", t["supplies"], amber, "rgba(156,87,41,0.085)" if not dark else "rgba(232,176,128,0.16)", "rgba(156,87,41,0.22)" if not dark else "rgba(232,176,128,0.34)"),
    ]

    # Build ONLY the bottom card according to variant
    if variant == "H1":
        # Tri-Tinted Porcelain Stage
        tray_style = (
            f"background: {'linear-gradient(180deg, #221A1D 0%, #1C1518 100%)' if dark else 'linear-gradient(180deg, #FFFDFC 0%, #F7F1ED 100%)'};"
            f"border: 0.85px solid {'rgba(255,255,255,0.10)' if dark else 'rgba(230,218,221,0.78)'};"
            f"box-shadow: inset 0 1px 0 {'rgba(255,255,255,0.06)' if dark else 'rgba(255,255,255,0.9)'};"
            f"border-radius: 18px; padding: 6px; position: relative; overflow: hidden;"
        )
        bays = []
        for idx, (k, name, ink, tint, ring) in enumerate(items):
            if idx > 0:
                bays.append(f'<div style="width:1px;height:44px;align-self:center;background:linear-gradient(180deg,transparent,{"rgba(255,255,255,0.10)" if dark else "rgba(230,218,221,0.85)"},transparent);"></div>')
            bays.append(f"""
            <div style="flex:1; display:flex; flex-direction:column; align-items:center; justify-content:center; gap:7px; padding:10px 4px; position:relative; border-radius:13px;
              background: radial-gradient(circle at 50% 24%, {tint} 0%, transparent 72%);">
              <div style="width:44px;height:44px;border-radius:14px;background:{hero_surf};border:0.8px solid {ring};
                display:flex;align-items:center;justify-content:center;box-shadow:0 3px 8px rgba(0,0,0,{'0.22' if dark else '0.04'});">
                {icon_svg(k, ink, 20)}
              </div>
              <div style="font-size:14.5px;font-weight:700;color:{text_primary};">{name}</div>
              <div style="width:18px;height:2.5px;border-radius:999px;background:{ink};opacity:0.82;"></div>
            </div>""")
        bottom_card = f'<div style="display:flex;align-items:stretch;{tray_style}">{"".join(bays)}</div>'

    elif variant == "H2":
        # Quiet Recessed Ceramic Well
        tray_style = (
            f"background: {'#1C1518' if dark else '#F6F4F5'};"
            f"border: 0.75px solid {'rgba(255,255,255,0.08)' if dark else 'rgba(42,29,33,0.07)'};"
            f"box-shadow: inset 0 2px 5px rgba(42,29,33,{'0.35' if dark else '0.045'}), inset 0 -1px 0 {'rgba(255,255,255,0.05)' if dark else 'rgba(255,255,255,0.85)'};"
            f"border-radius: 18px; padding: 6px;"
        )
        bays = []
        for idx, (k, name, ink, tint, ring) in enumerate(items):
            if idx > 0:
                bays.append(f'<div style="width:1px;height:42px;align-self:center;background:linear-gradient(180deg,transparent,{"rgba(255,255,255,0.08)" if dark else "rgba(42,29,33,0.09)"},transparent);"></div>')
            bays.append(f"""
            <div style="flex:1; display:flex; flex-direction:column; align-items:center; justify-content:center; gap:7px; padding:10px 4px;">
              <div style="width:44px;height:44px;border-radius:14px;background:{tint};border:0.75px solid {ring};
                display:flex;align-items:center;justify-content:center;">
                {icon_svg(k, ink, 20)}
              </div>
              <div style="font-size:14.5px;font-weight:700;color:{text_primary};">{name}</div>
              <div style="width:18px;height:2.5px;border-radius:999px;background:{ink};opacity:0.78;"></div>
            </div>""")
        bottom_card = f'<div style="display:flex;align-items:stretch;{tray_style}">{"".join(bays)}</div>'

    elif variant == "H3":
        # Editorial Porcelain Split-Bays (3 tinted micro-bays inside quiet outer veil)
        tray_style = (
            f"background: {'#1B1517' if dark else '#F9F7F8'};"
            f"border: 0.7px solid {'rgba(255,255,255,0.07)' if dark else 'rgba(230,218,221,0.65)'};"
            f"border-radius: 18px; padding: 6px; display:flex; gap: 6px;"
        )
        bays = []
        for k, name, ink, tint, ring in items:
            bay_bg = f"linear-gradient(180deg, {tint} 0%, {hero_surf} 100%)"
            bays.append(f"""
            <div style="flex:1; display:flex; flex-direction:column; align-items:center; justify-content:center; gap:7px; padding:10px 4px;
              background:{bay_bg}; border-radius:13px; border:0.75px solid {ring};">
              <div style="width:40px;height:40px;border-radius:12px;background:{tint};
                display:flex;align-items:center;justify-content:center;">
                {icon_svg(k, ink, 19)}
              </div>
              <div style="font-size:14px;font-weight:700;color:{text_primary};">{name}</div>
              <div style="width:16px;height:2.5px;border-radius:999px;background:{ink};opacity:0.82;"></div>
            </div>""")
        bottom_card = f'<div style="{tray_style}">{"".join(bays)}</div>'

    elif variant == "H4":
        # Velvet Plum Signature Dock (counterfactual dark polarity)
        tray_style = (
            "background: linear-gradient(155deg, #322027 0%, #24181C 100%);"
            "border: 0.85px solid rgba(230,200,125,0.22);"
            "box-shadow: inset 0 1px 0 rgba(255,255,255,0.12), 0 6px 16px rgba(42,29,33,0.16);"
            "border-radius: 18px; padding: 6px;"
        )
        dark_items = [
            ("stores", t["stores"], "#F27B9B", "rgba(242,123,155,0.16)", "rgba(242,123,155,0.32)"),
            ("services", t["services"], "#7CC4CA", "rgba(124,196,202,0.16)", "rgba(124,196,202,0.32)"),
            ("supplies", t["supplies"], "#ECC094", "rgba(236,192,148,0.16)", "rgba(236,192,148,0.32)"),
        ]
        bays = []
        for idx, (k, name, ink, tint, ring) in enumerate(dark_items):
            if idx > 0:
                bays.append('<div style="width:1px;height:44px;align-self:center;background:linear-gradient(180deg,transparent,rgba(255,248,250,0.14),transparent);"></div>')
            bays.append(f"""
            <div style="flex:1; display:flex; flex-direction:column; align-items:center; justify-content:center; gap:7px; padding:10px 4px;">
              <div style="width:44px;height:44px;border-radius:14px;background:{tint};border:0.8px solid {ring};
                display:flex;align-items:center;justify-content:center;">
                {icon_svg(k, ink, 20)}
              </div>
              <div style="font-size:14.5px;font-weight:700;color:#FFF8FA;">{name}</div>
              <div style="width:18px;height:2.5px;border-radius:999px;background:{ink};opacity:0.9;"></div>
            </div>""")
        bottom_card = f'<div style="display:flex;align-items:stretch;{tray_style}">{"".join(bays)}</div>'

    elif variant == "H5":
        # Pure Minimalist Alabaster Control
        tray_style = (
            f"background: {'#21191C' if dark else '#FAF8F9'};"
            f"border: 0.7px solid {'rgba(59,45,50,0.85)' if dark else 'rgba(230,218,221,0.72)'};"
            f"border-radius: 18px; padding: 6px;"
        )
        bays = []
        for idx, (k, name, ink, tint, ring) in enumerate(items):
            if idx > 0:
                bays.append(f'<div style="width:1px;height:42px;align-self:center;background:{"rgba(59,45,50,0.75)" if dark else "rgba(230,218,221,0.75)"};"></div>')
            bays.append(f"""
            <div style="flex:1; display:flex; flex-direction:column; align-items:center; justify-content:center; gap:7px; padding:10px 4px;">
              <div style="width:44px;height:44px;border-radius:14px;background:{tint};border:0.65px solid {ring};
                display:flex;align-items:center;justify-content:center;">
                {icon_svg(k, ink, 20)}
              </div>
              <div style="font-size:14.5px;font-weight:700;color:{text_primary};">{name}</div>
              <div style="width:18px;height:2.5px;border-radius:999px;background:{ink};opacity:0.75;"></div>
            </div>""")
        bottom_card = f'<div style="display:flex;align-items:stretch;{tray_style}">{"".join(bays)}</div>'

    else:
        # H6 — Luminous Tri-Chromatic Ceramic Tray (Synthesis Winner)
        if high_contrast:
            tray_bg = "#2B2024" if dark else "#F7F1ED"
            tray_bdr = "1.5px solid rgba(255,248,250,0.62)" if dark else "1.5px solid rgba(42,29,33,0.62)"
            div_col = "rgba(255,248,250,0.52)" if dark else "rgba(42,29,33,0.52)"
            inner_top = "none"
        else:
            tray_bg = (
                "linear-gradient(180deg, #21191C 0%, #1A1316 100%)"
                if dark
                else "linear-gradient(180deg, #FFFDFC 0%, #F7F4F5 100%)"
            )
            tray_bdr = (
                "0.85px solid rgba(255,248,250,0.11)"
                if dark
                else "0.85px solid rgba(230,218,221,0.82)"
            )
            div_col = "rgba(255,248,250,0.12)" if dark else "rgba(230,218,221,0.88)"
            inner_top = (
                "inset 0 1px 0 rgba(255,255,255,0.07)"
                if dark
                else "inset 0 1px 0 rgba(255,255,255,0.95)"
            )

        bays = []
        for idx, (k, name, ink, tint, ring) in enumerate(items):
            if idx > 0:
                bays.append(f'<div style="width:1px;height:44px;align-self:center;background:linear-gradient(180deg,transparent,{div_col},transparent);flex-shrink:0;"></div>')
            halo_opacity = "0" if high_contrast else ("0.11" if dark else "0.055")
            rgb_map = {
                "stores": "224,90,126" if dark else "203,38,84",
                "services": "100,170,176" if dark else "43,105,113",
                "supplies": "232,176,128" if dark else "156,87,41",
            }
            halo = f"radial-gradient(circle at 50% 28%, rgba({rgb_map[k]},{halo_opacity}) 0%, transparent 72%)"
            med_bg = (
                (hero_surf if high_contrast else f"linear-gradient(180deg, rgba({rgb_map[k]},{'0.20' if dark else '0.10'}) 0%, rgba({rgb_map[k]},{'0.10' if dark else '0.03'}) 100%), {hero_surf}")
            )
            med_bdr = (
                f"1.5px solid {text_primary}"
                if high_contrast
                else f"0.8px solid rgba({rgb_map[k]},{'0.36' if dark else '0.22'})"
            )
            med_shadow = (
                "none"
                if (dark or high_contrast)
                else f"inset 0 1px 0 rgba(255,255,255,0.85), 0 3px 8px rgba({rgb_map[k]},0.08)"
            )
            glyph_ink = text_primary if high_contrast else ink
            bays.append(f"""
            <div style="flex:1; display:flex; flex-direction:column; align-items:center; justify-content:center; gap:7px; padding:10px 4px;
              background:{halo};">
              <div style="width:44px;height:44px;border-radius:14px;background:{med_bg};border:{med_bdr};
                display:flex;align-items:center;justify-content:center;box-shadow:{med_shadow};">
                {icon_svg(k, glyph_ink, 20)}
              </div>
              <div style="font-size:14.5px;font-weight:700;color:{text_primary};">{name}</div>
              <div style="width:18px;height:2.5px;border-radius:999px;background:{glyph_ink};opacity:{'1' if high_contrast else '0.82'};"></div>
            </div>""")
        bottom_card = f"""
        <div style="display:flex;align-items:stretch;background:{tray_bg};border:{tray_bdr};
          box-shadow:{inner_top};border-radius:18px;padding:6px;overflow:hidden;">
          {"".join(bays)}
        </div>
        """

    return f"""<!DOCTYPE html>
<html dir="ltr">
<head><meta charset="utf-8"><style>
{FONTS_CSS}
* {{ box-sizing: border-box; margin: 0; padding: 0; font-family: 'Beiruti', -apple-system, BlinkMacSystemFont, sans-serif; }}
body {{ background: {bg}; }}
.screen {{
  position: fixed; top: 0; left: 0; width: 393px; height: 475px;
  background: {bg}; padding: 12px 14px; direction: {dir_str};
  display: flex; flex-direction: column; gap: 8px;
}}
.tag {{
  align-self: flex-start; font-size: 11px; font-weight: 700; direction: ltr;
  color: {crimson}; background: rgba(203,38,84,{'0.18' if dark else '0.09'});
  padding: 3px 10px; border-radius: 999px;
}}
.hero {{
  background: {hero_surf}; border-radius: 20px; border: 0.8px solid {hero_border};
  display: flex; flex-direction: column; overflow: hidden;
}}
</style></head>
<body>
<div class="screen">
  <div class="tag">{badge}</div>
  <div class="hero">
    <!-- Untouched Pet Header -->
    <div style="display:flex;align-items:center;justify-content:space-between;padding:10px 16px 8px;">
      <div style="display:flex;align-items:center;gap:10px;">
        <div style="width:48px;height:48px;border-radius:999px;border:2px solid {care};background:linear-gradient(135deg,#76B555,#46874A);
          display:flex;align-items:center;justify-content:center;color:#fff;font-size:18px;font-weight:700;">🦜</div>
        <div>
          <div style="font-size:20px;font-weight:700;color:{text_primary};line-height:1.1;">{t['pet']}</div>
          <div style="font-size:13px;font-weight:600;color:{care};margin-top:1px;">{t['kind']}</div>
        </div>
      </div>
      <div style="padding:7px 14px;border-radius:999px;background:{'#2B2024' if dark else '#F7F1ED'};
        font-size:13px;font-weight:700;color:{care};">{t['switch']} ⇅</div>
    </div>

    <!-- Untouched Order Primary Panel -->
    <div style="margin:0 12px; padding:13px 14px; border-radius:20px; background:{primary_bg}; border:0.8px solid {primary_border};">
      <div style="display:flex;align-items:center;gap:6px;font-size:12.5px;color:{text_secondary};">
        {icon_svg('box', crimson, 15)}
        <span>{t['order_tag']}</span>
      </div>
      <div style="font-size:24px;font-weight:700;color:{text_primary};margin-top:4px;line-height:1.15;">{t['order_title']}</div>
      <div style="font-size:14px;color:{text_secondary};margin-top:2px;">{t['order_sub']}</div>
      <div style="display:flex;align-items:center;gap:5px;margin-top:12px;">
        <div style="width:26px;height:26px;border-radius:999px;background:{crimson};box-shadow:0 0 0 4px rgba(203,38,84,0.16);flex-shrink:0;"></div>
        <div style="flex:1;height:3.5px;border-radius:99px;border:1px solid {crimson};"></div>
        <div style="flex:1;height:3.5px;border-radius:99px;border:1px solid {crimson};"></div>
        <div style="flex:1;height:3.5px;border-radius:99px;border:1px solid {crimson};"></div>
        <div style="flex:1;height:3.5px;border-radius:99px;border:1px solid {crimson};"></div>
        <div style="flex:1;height:3.5px;border-radius:99px;border:1px solid {crimson};"></div>
        <div style="flex:1;height:3.5px;border-radius:99px;border:1px solid {crimson};"></div>
      </div>
      <div style="display:flex;align-items:center;justify-content:space-between;margin-top:10px;">
        <span style="font-size:15px;font-weight:700;color:{crimson};">{t['track']}</span>
        <span style="font-size:12px;color:{text_secondary};">{t['stage']}</span>
      </div>
    </div>

    <!-- Untouched Scope Line -->
    <div style="display:flex;align-items:center;gap:6px;padding:11px 16px 8px;font-size:13.5px;font-weight:700;color:{text_primary};">
      {icon_svg('grid', text_primary, 15)}
      <span>{t['browsing']}</span>
    </div>

    <!-- ONLY TARGET: Bottom Action Card -->
    <div style="padding:0 12px 12px;">
      {bottom_card}
    </div>
  </div>
</div>
</body></html>
"""


SPECS = [
    ("H1-tri-tint-porcelain-ar-light.png", "H1", "H1 · R1 · Tri-Tinted Porcelain Stage", "ar", False, False),
    ("H2-recessed-well-ar-light.png", "H2", "H2 · R1 · Quiet Recessed Ceramic Well", "ar", False, False),
    ("H3-split-bays-ar-light.png", "H3", "H3 · R2 · Editorial Split-Bays", "ar", False, False),
    ("H4-velvet-dock-ar-light.png", "H4", "H4 · R2 · Velvet Plum Dock (Counterfactual)", "ar", False, False),
    ("H5-minimal-alabaster-ar-light.png", "H5", "H5 · R3 · Pure Minimalist Alabaster Control", "ar", False, False),
    ("H6-ceramic-tri-chroma-ar-light.png", "H6", "H6 · R3 · Winner · Luminous Tri-Chromatic Ceramic (AR Light)", "ar", False, False),
    ("H6-ceramic-tri-chroma-ar-dark.png", "H6", "H6 · Luminous Tri-Chromatic Ceramic (AR Dark)", "ar", True, False),
    ("H6-ceramic-tri-chroma-en-light.png", "H6", "H6 · Luminous Tri-Chromatic Ceramic (EN LTR)", "en", False, False),
    ("H6-ceramic-tri-chroma-hc-light.png", "H6", "H6 · Increased Contrast Verification", "ar", False, True),
]

for fname, var, badge, loc, dark, hc in SPECS:
    render_html(build_html(var, badge, loc, dark, hc), OUT / fname)
    print(f"Rendered {fname}")
