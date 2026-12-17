#!/usr/bin/env python3
"""Render same-viewport PNG prototypes for all 6 AXIOM OMEGA candidates + state/locale/theme variants."""
import os
import subprocess
from pathlib import Path

ROOT = Path("/Users/mohammedahmed/Desktop/PurePets/PurePetsProjects/Pure Pets Users IOS")
ART = ROOT / "DesignArtifacts/OrderSuccessAXO-2026-12-17/prototypes"
FONTS = ROOT / "Pure Pets/Resources"
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"

ART.mkdir(parents=True, exist_ok=True)

FONT_CSS = f"""
@font-face {{
  font-family: 'Beiruti';
  src: url('file://{FONTS}/Beiruti-Regular.ttf') format('truetype');
  font-weight: 400;
}}
@font-face {{
  font-family: 'Beiruti';
  src: url('file://{FONTS}/Beiruti-Medium.ttf') format('truetype');
  font-weight: 500;
}}
@font-face {{
  font-family: 'Beiruti';
  src: url('file://{FONTS}/Beiruti-Bold.ttf') format('truetype');
  font-weight: 700;
}}
@font-face {{
  font-family: 'Beiruti';
  src: url('file://{FONTS}/Beiruti-Black.ttf') format('truetype');
  font-weight: 900;
}}
"""

THEMES = {
    "light": {
        "bg": "#F8F8F9",
        "card": "#FFFFFF",
        "elevated": "#FFFDFC",
        "porcelain": "#F7F1ED",
        "softRose": "#F6E2E8",
        "roseTint": "rgba(246, 226, 232, 0.36)",
        "roseHero": "linear-gradient(180deg, rgba(246,226,232,0.58) 0%, rgba(248,248,249,0.0) 100%)",
        "border": "#EEDDE3",
        "borderSoft": "rgba(238, 221, 227, 0.85)",
        "primary": "#CB2654",
        "primaryPressed": "#A91E46",
        "primarySoft": "rgba(203, 38, 84, 0.09)",
        "primaryBorder": "rgba(203, 38, 84, 0.22)",
        "success": "#249A48",
        "successSoft": "rgba(52, 199, 89, 0.12)",
        "successBorder": "rgba(52, 199, 89, 0.26)",
        "text": "#2A1D21",
        "textSec": "#75666B",
        "mutedPlate": "#F1ECEF",
        "dockBg": "rgba(248, 248, 249, 0.94)",
        "shadow": "0 6px 20px rgba(42, 29, 33, 0.05)",
        "btnShadow": "0 8px 18px rgba(203, 38, 84, 0.22)",
        "statusText": "#2A1D21",
    },
    "dark": {
        "bg": "#0E0B0C",
        "card": "#171214",
        "elevated": "#21191C",
        "porcelain": "#2B2024",
        "softRose": "#2B2024",
        "roseTint": "rgba(203, 38, 84, 0.14)",
        "roseHero": "linear-gradient(180deg, rgba(203,38,84,0.22) 0%, rgba(14,11,12,0.0) 100%)",
        "border": "#3B2D32",
        "borderSoft": "rgba(59, 45, 50, 0.95)",
        "primary": "#CB2654",
        "primaryPressed": "#A91E46",
        "primarySoft": "rgba(203, 38, 84, 0.20)",
        "primaryBorder": "rgba(224, 90, 126, 0.36)",
        "success": "#30D158",
        "successSoft": "rgba(48, 209, 88, 0.16)",
        "successBorder": "rgba(48, 209, 88, 0.32)",
        "text": "#FFF8FA",
        "textSec": "#C2B4B9",
        "mutedPlate": "#261E21",
        "dockBg": "rgba(14, 11, 12, 0.94)",
        "shadow": "0 8px 22px rgba(0, 0, 0, 0.35)",
        "btnShadow": "0 8px 20px rgba(203, 38, 84, 0.32)",
        "statusText": "#FFF8FA",
    },
}

STRINGS = {
    "ar": {
        "dir": "rtl",
        "title": "تم إنشاء طلبك بنجاح",
        "subtitle": "شكرًا لتسوقك مع بيوربتس.",
        "refLabel": "مرجع الطلب",
        "copy": "نسخ",
        "copied": "تم النسخ",
        "payLabel": "الدفع",
        "payCod": "تم إنشاء الطلب بنجاح. سيتم الدفع نقدًا عند الاستلام.",
        "payPaid": "تمت عملية الدفع بنجاح.",
        "totalLabel": "الإجمالي المؤكد",
        "itemsBadge": "٣ منتجات",
        "nextTitle": "ماذا بعد؟",
        "nextSub": "سنطلعك على كل مرحلة حتى يصل طلبك.",
        "s1": "تم استلام الطلب",
        "s2": "الخطوة التالية: التجهيز لدى المزود",
        "s3": "ثم: التوصيل والتسليم",
        "s1Short": "استلام الطلب",
        "s2Short": "التجهيز",
        "s3Short": "التوصيل",
        "hint": "افتح طلبك للاطلاع على آخر تحديثات التجهيز والتوصيل المؤكدة.",
        "ctaPrimary": "عرض الطلب",
        "ctaSecondary": "متابعة التسوق",
        "ctaHome": "الرئيسية",
        "ctaHomeFull": "العودة للرئيسية",
        "codPill": "نقدًا عند الاستلام",
        "paidPill": "مدفوع بالكامل",
    },
    "en": {
        "dir": "ltr",
        "title": "Order placed successfully",
        "subtitle": "Thank you for shopping with Pure Pets.",
        "refLabel": "Order reference",
        "copy": "Copy",
        "copied": "Copied",
        "payLabel": "Payment",
        "payCod": "Your order was placed successfully. Pay in cash when it arrives.",
        "payPaid": "Payment completed successfully.",
        "totalLabel": "Confirmed total",
        "itemsBadge": "3 items",
        "nextTitle": "What happens next",
        "nextSub": "We’ll guide you through every stage until your order arrives.",
        "s1": "Order received",
        "s2": "Next: preparation by the provider",
        "s3": "Then: delivery and handover",
        "s1Short": "Received",
        "s2Short": "Preparation",
        "s3Short": "Delivery",
        "hint": "Open your order for the latest confirmed progress and delivery updates.",
        "ctaPrimary": "View Order",
        "ctaSecondary": "Continue Shopping",
        "ctaHome": "Home",
        "ctaHomeFull": "Back to Home",
        "codPill": "Cash on Delivery",
        "paidPill": "Paid in Full",
    },
}

SVG_CHECK = '<svg viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" stroke-width="2.8" stroke-linecap="round" stroke-linejoin="round"><path d="M5 13l4 4L19 7"/></svg>'
SVG_BOX = '<svg viewBox="0 0 24 24" width="17" height="17" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 2l9 4.5v11L12 22l-9-4.5v-11L12 2z"/><path d="M12 22V11.5"/><path d="M21 6.5L12 11.5 3 6.5"/></svg>'
SVG_CAR = '<svg viewBox="0 0 24 24" width="17" height="17" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M5 17h14v-5l-2-5H7l-2 5v5z"/><circle cx="7.5" cy="17.5" r="1.8"/><circle cx="16.5" cy="17.5" r="1.8"/></svg>'
SVG_COPY = '<svg viewBox="0 0 24 24" width="15" height="15" fill="none" stroke="currentColor" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"><rect x="9" y="9" width="11" height="11" rx="2"/><path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"/></svg>'
SVG_CASH = '<svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="2" y="6" width="20" height="12" rx="2.5"/><circle cx="12" cy="12" r="2.8"/></svg>'
SVG_CARD = '<svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="2" y="5" width="20" height="14" rx="2.5"/><path d="M2 10h20"/><path d="M6 15h4"/></svg>'
SVG_CART = '<svg viewBox="0 0 24 24" width="17" height="17" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="9" cy="20" r="1.5"/><circle cx="18" cy="20" r="1.5"/><path d="M2 3h3l2.6 12.2a2 2 0 0 0 2 1.6h8.8a2 2 0 0 0 2-1.5L22 7H6"/></svg>'
SVG_HOME = '<svg viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 10.5L12 3l9 7.5"/><path d="M5 9.5V20a1 1 0 0 0 1 1h12a1 1 0 0 0 1-1V9.5"/></svg>'
SVG_INFO = '<svg viewBox="0 0 24 24" width="14" height="14" fill="none" stroke="currentColor" stroke-width="2"><circle cx="12" cy="12" r="9.5"/><path d="M12 10v6"/><circle cx="12" cy="7.2" r="0.8" fill="currentColor"/></svg>'
SVG_PAW = '<svg viewBox="0 0 24 24" width="14" height="14" fill="currentColor"><circle cx="6.5" cy="9" r="2.1"/><circle cx="11" cy="6.2" r="2.1"/><circle cx="15.8" cy="7.5" r="2.1"/><circle cx="18.6" cy="11.5" r="1.9"/><path d="M12 11.2c-3.1 0-5.4 2.5-5.4 5 0 1.8 1.4 3 3.2 2.7 1.1-.2 1.6-.3 2.2-.3s1.1.1 2.2.3c1.8.3 3.2-.9 3.2-2.7 0-2.5-2.3-5-5.4-5z"/></svg>'

def status_bar(t):
    return f"""
    <div style="height:48px;display:flex;align-items:center;justify-content:space-between;padding:12px 26px 4px;font-family:-apple-system,sans-serif;font-weight:700;font-size:15px;color:{t['statusText']};direction:ltr;flex-shrink:0;">
      <span>5:15</span>
      <div style="display:flex;align-items:center;gap:6px;font-size:12px;">
        <span>•••</span>
        <span>Wi-Fi</span>
        <span style="background:#34C759;color:#fff;padding:1px 6px;border-radius:6px;font-size:11px;">74</span>
      </div>
    </div>
    """

def emblem_svg(t, size=84, show_paw=True):
    paw_html = f"""<div style="position:absolute;bottom:-2px;inset-inline-end:-2px;width:24px;height:24px;border-radius:12px;background:{t['primary']};color:#fff;display:flex;align-items:center;justify-content:center;border:2.5px solid {t['card']};box-shadow:0 3px 8px rgba(203,38,84,0.28);">{SVG_PAW}</div>""" if show_paw else ""
    return f"""
    <div style="position:relative;width:{size}px;height:{size}px;display:flex;align-items:center;justify-content:center;">
      <div style="position:absolute;inset:-10px;border-radius:999px;background:radial-gradient(circle, {t['primarySoft']} 0%, transparent 72%);"></div>
      <div style="width:{size}px;height:{size}px;border-radius:999px;background:{t['card']};border:1.5px solid {t['border']};box-shadow:0 10px 26px rgba(203,38,84,0.16);display:flex;align-items:center;justify-content:center;position:relative;">
        <svg viewBox="0 0 100 100" width="{size-10}" height="{size-10}">
          <circle cx="50" cy="50" r="44" fill="none" stroke="{t['primary']}" stroke-width="3.2" stroke-linecap="round"/>
          <path d="M30 52 L44 66 L72 37" fill="none" stroke="{t['primary']}" stroke-width="6.8" stroke-linecap="round" stroke-linejoin="round"/>
        </svg>
        {paw_html}
      </div>
    </div>
    """

def wrap_page(body, t, lang, scale=1.0, badge_label=""):
    s = STRINGS[lang]
    return f"""<!DOCTYPE html>
<html lang="{lang}" dir="ltr">
<head>
<meta charset="utf-8"/>
<style>
{FONT_CSS}
* {{ box-sizing: border-box; margin: 0; padding: 0; }}
html, body {{
  width: 520px;
  height: 900px;
  overflow: hidden;
  background: {t['bg']};
  color: {t['text']};
  font-family: 'Beiruti', -apple-system, sans-serif;
  -webkit-font-smoothing: antialiased;
  font-size: {16 * scale}px;
}}
.screen {{
  position: fixed;
  top: 0;
  left: 0;
  width: 393px;
  height: 852px;
  direction: {s['dir']};
  display: flex;
  flex-direction: column;
  overflow: hidden;
  background: {t['bg']};
}}
.ltr-code {{
  direction: ltr;
  unicode-bidi: isolate;
  font-family: -apple-system, 'SF Pro Rounded', sans-serif;
  font-variant-numeric: tabular-nums;
  letter-spacing: 0.4px;
}}
.badge-tag {{
  position: absolute;
  top: 50px;
  inset-inline-end: 14px;
  font-size: 10px;
  font-family: -apple-system, sans-serif;
  font-weight: 700;
  color: {t['textSec']};
  background: {t['card']};
  border: 1px solid {t['border']};
  padding: 2px 7px;
  border-radius: 999px;
  opacity: 0.72;
  z-index: 20;
}}
</style>
</head>
<body>
<div class="screen">
  {status_bar(t)}
  {f'<div class="badge-tag">{badge_label}</div>' if badge_label else ''}
  {body}
</div>
</body>
</html>"""

def fixed_rail_journey(t, s, compact=False):
    pad = "10px 12px" if compact else "11px 14px"
    row_h = "44px" if compact else "48px"
    return f"""
    <div style="display:flex;flex-direction:column;gap:0;position:relative;">
      <!-- Row 1: Confirmed -->
      <div style="display:flex;align-items:center;gap:12px;min-height:{row_h};padding:4px 10px;">
        <div style="width:36px;flex:0 0 36px;display:flex;flex-direction:column;align-items:center;position:relative;">
          <div style="width:34px;height:34px;border-radius:11px;background:{t['successSoft']};border:1px solid {t['successBorder']};color:{t['success']};display:flex;align-items:center;justify-content:center;z-index:2;">{SVG_CHECK}</div>
          <div style="position:absolute;top:34px;width:2px;height:18px;background:{t['primaryBorder']};z-index:1;"></div>
        </div>
        <div style="flex:1;min-width:0;font-weight:700;font-size:0.98em;color:{t['text']};">{s['s1']}</div>
      </div>
      <!-- Row 2: Next Expected -->
      <div style="display:flex;align-items:center;gap:12px;min-height:{row_h};padding:6px 10px;background:{t['roseTint']};border:1px solid {t['primaryBorder']};border-radius:14px;">
        <div style="width:36px;flex:0 0 36px;display:flex;flex-direction:column;align-items:center;position:relative;">
          <div style="width:34px;height:34px;border-radius:11px;background:{t['card']};border:1.5px solid {t['primary']};color:{t['primary']};display:flex;align-items:center;justify-content:center;z-index:2;">{SVG_BOX}</div>
          <div style="position:absolute;top:34px;width:2px;height:20px;background:{t['border']};z-index:1;"></div>
        </div>
        <div style="flex:1;min-width:0;font-weight:700;font-size:0.98em;color:{t['text']};">{s['s2']}</div>
      </div>
      <!-- Row 3: Upcoming -->
      <div style="display:flex;align-items:center;gap:12px;min-height:{row_h};padding:4px 10px;">
        <div style="width:36px;flex:0 0 36px;display:flex;flex-direction:column;align-items:center;">
          <div style="width:34px;height:34px;border-radius:11px;background:{t['mutedPlate']};border:1px solid {t['borderSoft']};color:{t['textSec']};display:flex;align-items:center;justify-content:center;z-index:2;">{SVG_CAR}</div>
        </div>
        <div style="flex:1;min-width:0;font-weight:500;font-size:0.95em;color:{t['textSec']};">{s['s3']}</div>
      </div>
    </div>
    """

def dock_buttons(t, s, stacked_secondary=False):
    if stacked_secondary:
        sec_html = f"""
        <div style="display:flex;flex-direction:column;gap:8px;">
          <div style="min-height:46px;padding:10px 14px;border-radius:16px;background:{t['card']};border:1px solid {t['border']};color:{t['text']};font-weight:700;font-size:0.95em;display:flex;align-items:center;justify-content:center;gap:8px;">{SVG_CART}<span>{s['ctaSecondary']}</span></div>
          <div style="min-height:42px;padding:8px 14px;border-radius:14px;color:{t['textSec']};font-weight:700;font-size:0.92em;display:flex;align-items:center;justify-content:center;gap:6px;">{SVG_HOME}<span>{s['ctaHomeFull']}</span></div>
        </div>
        """
    else:
        sec_html = f"""
        <div style="display:grid;grid-template-columns:1.35fr 0.85fr;gap:8px;">
          <div style="height:46px;border-radius:16px;background:{t['card']};border:1px solid {t['border']};color:{t['text']};font-weight:700;font-size:0.96em;display:flex;align-items:center;justify-content:center;gap:7px;">{SVG_CART}<span>{s['ctaSecondary']}</span></div>
          <div style="height:46px;border-radius:16px;background:{t['porcelain']};border:1px solid {t['borderSoft']};color:{t['textSec']};font-weight:700;font-size:0.94em;display:flex;align-items:center;justify-content:center;gap:6px;">{SVG_HOME}<span>{s['ctaHome']}</span></div>
        </div>
        """
    return f"""
    <div style="padding:12px 20px 24px;background:{t['dockBg']};border-top:1px solid {t['borderSoft']};display:flex;flex-direction:column;gap:8px;flex-shrink:0;">
      <div style="min-height:54px;padding:12px 18px;border-radius:18px;background:{t['primary']};color:#fff;font-weight:700;font-size:1.06em;display:flex;align-items:center;justify-content:center;gap:9px;box-shadow:{t['btnShadow']};">{SVG_BOX}<span>{s['ctaPrimary']}</span></div>
      {sec_html}
    </div>
    """

# C1: Perforated Boutique Dispatch Ticket
def build_c1(t, s):
    return f"""
    <div style="flex:1;padding:6px 20px 10px;display:flex;flex-direction:column;justify-content:space-between;overflow:hidden;">
      <div style="background:{t['card']};border:1px solid {t['border']};border-radius:26px;box-shadow:{t['shadow']};overflow:hidden;position:relative;flex:1;display:flex;flex-direction:column;">
        <!-- Ticket Top Crest -->
        <div style="background:linear-gradient(180deg, {t['softRose']} 0%, {t['card']} 100%);padding:18px 18px 14px;display:flex;flex-direction:column;align-items:center;gap:8px;text-align:center;">
          {emblem_svg(t, size=74)}
          <div style="font-size:1.55em;font-weight:900;line-height:1.12;color:{t['text']};">{s['title']}</div>
          <div style="font-size:0.95em;color:{t['textSec']};">{s['subtitle']}</div>
        </div>
        <!-- Perforation Notch Divider -->
        <div style="position:relative;height:20px;display:flex;align-items:center;padding:0 18px;">
          <div style="position:absolute;left:-10px;width:20px;height:20px;border-radius:10px;background:{t['bg']};border:1px solid {t['border']};"></div>
          <div style="width:100%;border-top:2px dashed {t['border']};"></div>
          <div style="position:absolute;right:-10px;width:20px;height:20px;border-radius:10px;background:{t['bg']};border:1px solid {t['border']};"></div>
        </div>
        <!-- Receipt Core -->
        <div style="padding:4px 16px 12px;display:flex;flex-direction:column;gap:10px;">
          <div style="display:flex;align-items:center;justify-content:space-between;background:{t['porcelain']};padding:10px 12px;border-radius:14px;">
            <div>
              <div style="font-size:0.78em;font-weight:700;color:{t['textSec']};">{s['refLabel']}</div>
              <div class="ltr-code" style="font-size:1.05em;font-weight:800;color:{t['text']};margin-top:1px;">PP-261217-VAPBBK</div>
            </div>
            <div style="padding:7px 12px;border-radius:11px;background:{t['card']};border:1px solid {t['primaryBorder']};color:{t['primary']};font-weight:700;font-size:0.86em;display:flex;align-items:center;gap:5px;">{SVG_COPY}<span>{s['copy']}</span></div>
          </div>
          <div style="display:flex;align-items:center;justify-content:space-between;gap:10px;padding:0 2px;">
            <div style="display:flex;align-items:center;gap:9px;flex:1;">
              <div style="width:34px;height:34px;border-radius:10px;background:{t['primarySoft']};color:{t['primary']};display:flex;align-items:center;justify-content:center;flex-shrink:0;">{SVG_CASH}</div>
              <div style="font-size:0.88em;line-height:1.3;color:{t['text']};">{s['payCod']}</div>
            </div>
            <div class="ltr-code" style="font-weight:800;font-size:0.95em;color:{t['primary']};white-space:nowrap;">245.00 QAR</div>
          </div>
        </div>
        <div style="height:1px;background:{t['borderSoft']};margin:0 16px;"></div>
        <!-- Embedded Journey -->
        <div style="padding:10px 14px 12px;display:flex;flex-direction:column;gap:6px;">
          <div style="font-weight:800;font-size:1.05em;color:{t['text']};padding:0 4px;">{s['nextTitle']}</div>
          {fixed_rail_journey(t, s, compact=True)}
        </div>
      </div>
    </div>
    {dock_buttons(t, s)}
    """

# C2: Edge-to-Edge Atmospheric Ribbon + Horizontal Progress Rail
def build_c2(t, s):
    return f"""
    <div style="position:absolute;top:0;left:0;right:0;height:270px;background:{t['roseHero']};pointer-events:none;"></div>
    <div style="flex:1;padding:10px 20px 10px;display:flex;flex-direction:column;gap:14px;position:relative;z-index:2;">
      <!-- Open Editorial Header -->
      <div style="display:flex;flex-direction:column;align-items:center;text-align:center;gap:7px;padding-top:6px;">
        {emblem_svg(t, size=82)}
        <div style="font-size:1.68em;font-weight:900;line-height:1.12;color:{t['text']};margin-top:4px;">{s['title']}</div>
        <div style="font-size:0.98em;color:{t['textSec']};">{s['subtitle']}</div>
      </div>
      <!-- Unified Ledger Card -->
      <div style="background:{t['card']};border:1px solid {t['border']};border-radius:22px;padding:14px 16px;box-shadow:{t['shadow']};display:flex;flex-direction:column;gap:12px;">
        <div style="display:flex;align-items:center;justify-content:space-between;gap:10px;">
          <div>
            <div style="font-size:0.80em;font-weight:700;color:{t['textSec']};">{s['refLabel']}</div>
            <div class="ltr-code" style="font-size:1.15em;font-weight:800;color:{t['text']};margin-top:2px;">PP-261217-VAPBBK</div>
          </div>
          <div style="padding:8px 13px;border-radius:12px;background:{t['primarySoft']};color:{t['primary']};font-weight:700;font-size:0.88em;display:flex;align-items:center;gap:6px;">{SVG_COPY}<span>{s['copy']}</span></div>
        </div>
        <div style="height:1px;background:{t['borderSoft']};"></div>
        <div style="display:flex;align-items:center;gap:11px;">
          <div style="width:40px;height:40px;border-radius:13px;background:{t['porcelain']};border:1px solid {t['border']};color:{t['primary']};display:flex;align-items:center;justify-content:center;flex-shrink:0;">{SVG_CASH}</div>
          <div style="flex:1;">
            <div style="display:flex;align-items:center;justify-content:space-between;">
              <span style="font-size:0.80em;font-weight:700;color:{t['textSec']};">{s['payLabel']}</span>
              <span class="ltr-code" style="font-size:0.92em;font-weight:800;color:{t['text']};">245.00 QAR</span>
            </div>
            <div style="font-size:0.92em;color:{t['text']};line-height:1.35;margin-top:2px;">{s['payCod']}</div>
          </div>
        </div>
      </div>
      <!-- Horizontal 3-Stage Stepper Card -->
      <div style="background:{t['card']};border:1px solid {t['border']};border-radius:22px;padding:15px 14px;box-shadow:{t['shadow']};display:flex;flex-direction:column;gap:12px;">
        <div style="display:flex;align-items:baseline;justify-content:space-between;">
          <span style="font-size:1.12em;font-weight:800;color:{t['text']};">{s['nextTitle']}</span>
          <span style="font-size:0.80em;color:{t['textSec']};">{s['itemsBadge']}</span>
        </div>
        <div style="display:grid;grid-template-columns:1fr 1fr 1fr;gap:6px;position:relative;padding-top:4px;">
          <div style="position:absolute;top:21px;left:18%;right:18%;height:2px;background:{t['border']};z-index:1;"></div>
          <div style="display:flex;flex-direction:column;align-items:center;text-align:center;gap:6px;z-index:2;">
            <div style="width:36px;height:36px;border-radius:12px;background:{t['successSoft']};border:1.5px solid {t['successBorder']};color:{t['success']};display:flex;align-items:center;justify-content:center;">{SVG_CHECK}</div>
            <span style="font-size:0.82em;font-weight:700;color:{t['text']};">{s['s1Short']}</span>
          </div>
          <div style="display:flex;flex-direction:column;align-items:center;text-align:center;gap:6px;z-index:2;">
            <div style="width:36px;height:36px;border-radius:12px;background:{t['softRose']};border:1.5px solid {t['primary']};color:{t['primary']};display:flex;align-items:center;justify-content:center;">{SVG_BOX}</div>
            <span style="font-size:0.82em;font-weight:800;color:{t['primary']};">{s['s2Short']}</span>
          </div>
          <div style="display:flex;flex-direction:column;align-items:center;text-align:center;gap:6px;z-index:2;">
            <div style="width:36px;height:36px;border-radius:12px;background:{t['mutedPlate']};border:1px solid {t['border']};color:{t['textSec']};display:flex;align-items:center;justify-content:center;">{SVG_CAR}</div>
            <span style="font-size:0.82em;font-weight:500;color:{t['textSec']};">{s['s3Short']}</span>
          </div>
        </div>
        <div style="background:{t['porcelain']};border-radius:12px;padding:9px 11px;display:flex;align-items:center;gap:8px;color:{t['textSec']};font-size:0.82em;line-height:1.35;">
          <span style="flex-shrink:0;">{SVG_INFO}</span>
          <span>{s['hint']}</span>
        </div>
      </div>
    </div>
    {dock_buttons(t, s)}
    """

# C3: Companion Care Passport (Horizontal Compact Hero + Tap-Anywhere Reference + Sticky Dock)
def build_c3(t, s):
    return f"""
    <div style="flex:1;padding:10px 20px 10px;display:flex;flex-direction:column;gap:12px;">
      <!-- Compact Horizontal Hero Band -->
      <div style="background:linear-gradient(135deg, {t['softRose']} 0%, {t['porcelain']} 100%);border:1px solid {t['border']};border-radius:24px;padding:14px 16px;display:flex;align-items:center;gap:14px;">
        {emblem_svg(t, size=60, show_paw=True)}
        <div style="flex:1;">
          <div style="font-size:1.38em;font-weight:900;line-height:1.15;color:{t['text']};">{s['title']}</div>
          <div style="font-size:0.90em;color:{t['textSec']};margin-top:2px;">{s['subtitle']}</div>
        </div>
      </div>
      <!-- Tap-Anywhere Reference Folio -->
      <div style="background:{t['card']};border:1px solid {t['border']};border-radius:22px;padding:14px 16px;box-shadow:{t['shadow']};display:flex;flex-direction:column;gap:11px;">
        <div style="background:{t['porcelain']};border:1px solid {t['borderSoft']};border-radius:14px;padding:11px 13px;display:flex;align-items:center;justify-content:space-between;gap:10px;">
          <div>
            <div style="font-size:0.78em;font-weight:700;color:{t['textSec']};">{s['refLabel']}</div>
            <div class="ltr-code" style="font-size:1.12em;font-weight:800;color:{t['text']};">PP-261217-VAPBBK</div>
          </div>
          <div style="padding:7px 12px;border-radius:10px;background:{t['primary']};color:#fff;font-weight:700;font-size:0.84em;display:flex;align-items:center;gap:5px;">{SVG_COPY}<span>{s['copy']}</span></div>
        </div>
        <div style="display:flex;align-items:center;justify-content:space-between;padding:4px 2px;">
          <span style="font-size:0.88em;color:{t['textSec']};">{s['totalLabel']} · {s['itemsBadge']}</span>
          <span class="ltr-code" style="font-size:1.05em;font-weight:800;color:{t['text']};">245.00 QAR</span>
        </div>
        <div style="height:1px;background:{t['borderSoft']};"></div>
        <div style="display:flex;align-items:flex-start;gap:10px;">
          <div style="width:36px;height:36px;border-radius:11px;background:{t['primarySoft']};color:{t['primary']};display:flex;align-items:center;justify-content:center;flex-shrink:0;">{SVG_CASH}</div>
          <div>
            <div style="font-size:0.80em;font-weight:700;color:{t['textSec']};">{s['payLabel']}</div>
            <div style="font-size:0.92em;line-height:1.35;color:{t['text']};">{s['payCod']}</div>
          </div>
        </div>
      </div>
      <!-- Pixel-Locked Journey Card -->
      <div style="background:{t['card']};border:1px solid {t['border']};border-radius:22px;padding:14px 14px 12px;box-shadow:{t['shadow']};display:flex;flex-direction:column;gap:8px;">
        <div>
          <div style="font-size:1.12em;font-weight:800;color:{t['text']};">{s['nextTitle']}</div>
          <div style="font-size:0.84em;color:{t['textSec']};">{s['nextSub']}</div>
        </div>
        {fixed_rail_journey(t, s)}
        <div style="background:{t['porcelain']};border-radius:11px;padding:8px 10px;display:flex;align-items:center;gap:7px;font-size:0.80em;color:{t['textSec']};">
          <span style="flex-shrink:0;">{SVG_INFO}</span><span>{s['hint']}</span>
        </div>
      </div>
    </div>
    {dock_buttons(t, s)}
    """

# C4: Asymmetric Bento Confirmation Folio + Condensed Next Step
def build_c4(t, s):
    return f"""
    <div style="flex:1;padding:10px 20px 10px;display:flex;flex-direction:column;gap:12px;">
      <div style="display:flex;flex-direction:column;align-items:center;text-align:center;gap:6px;padding:6px 0 2px;">
        {emblem_svg(t, size=74)}
        <div style="font-size:1.58em;font-weight:900;line-height:1.15;color:{t['text']};">{s['title']}</div>
        <div style="font-size:0.94em;color:{t['textSec']};">{s['subtitle']}</div>
      </div>
      <!-- Reference Full-Width Pill -->
      <div style="background:{t['card']};border:1px solid {t['border']};border-radius:18px;padding:12px 14px;display:flex;align-items:center;justify-content:space-between;box-shadow:{t['shadow']};">
        <div>
          <div style="font-size:0.78em;font-weight:700;color:{t['textSec']};">{s['refLabel']}</div>
          <div class="ltr-code" style="font-size:1.12em;font-weight:800;color:{t['text']};">PP-261217-VAPBBK</div>
        </div>
        <div style="width:40px;height:40px;border-radius:12px;background:{t['primarySoft']};color:{t['primary']};display:flex;align-items:center;justify-content:center;">{SVG_COPY}</div>
      </div>
      <!-- 2-Column Bento Tiles -->
      <div style="display:grid;grid-template-columns:1fr 1fr;gap:10px;">
        <div style="background:{t['card']};border:1px solid {t['border']};border-radius:20px;padding:14px;box-shadow:{t['shadow']};display:flex;flex-direction:column;gap:6px;">
          <span style="font-size:0.78em;font-weight:700;color:{t['textSec']};">{s['totalLabel']}</span>
          <span class="ltr-code" style="font-size:1.22em;font-weight:900;color:{t['primary']};">245.00 QAR</span>
          <span style="font-size:0.82em;color:{t['textSec']};">{s['itemsBadge']}</span>
        </div>
        <div style="background:{t['porcelain']};border:1px solid {t['border']};border-radius:20px;padding:14px;display:flex;flex-direction:column;gap:6px;">
          <div style="display:flex;align-items:center;gap:6px;color:{t['primary']};font-weight:700;font-size:0.82em;">{SVG_CASH}<span>{s['codPill']}</span></div>
          <span style="font-size:0.82em;line-height:1.35;color:{t['text']};">{s['payCod']}</span>
        </div>
      </div>
      <!-- Condensed Next-Step Disclosure Card -->
      <div style="background:{t['card']};border:1px solid {t['border']};border-radius:20px;padding:14px 15px;box-shadow:{t['shadow']};display:flex;flex-direction:column;gap:9px;">
        <div style="display:flex;align-items:center;justify-content:space-between;">
          <span style="font-weight:800;font-size:1.05em;">{s['nextTitle']}</span>
          <span style="font-size:0.78em;font-weight:700;color:{t['success']};background:{t['successSoft']};padding:3px 9px;border-radius:999px;">{s['s1']} ✓</span>
        </div>
        <div style="background:{t['roseTint']};border:1px solid {t['primaryBorder']};border-radius:14px;padding:11px 12px;display:flex;align-items:center;gap:10px;">
          <div style="width:34px;height:34px;border-radius:10px;background:{t['card']};color:{t['primary']};display:flex;align-items:center;justify-content:center;flex-shrink:0;">{SVG_BOX}</div>
          <div style="font-weight:700;font-size:0.94em;color:{t['text']};">{s['s2']}</div>
        </div>
        <div style="font-size:0.82em;color:{t['textSec']};display:flex;align-items:center;gap:6px;">{SVG_INFO}<span>{s['hint']}</span></div>
      </div>
    </div>
    {dock_buttons(t, s)}
    """

# C5: Minimal Native HIG Control (Baseline Benchmark Control)
def build_c5(t, s):
    return f"""
    <div style="flex:1;padding:18px 20px 10px;display:flex;flex-direction:column;gap:16px;">
      <div style="display:flex;flex-direction:column;align-items:center;text-align:center;gap:8px;padding-top:10px;">
        <div style="width:64px;height:64px;border-radius:32px;background:{t['successSoft']};color:{t['success']};display:flex;align-items:center;justify-content:center;">
          <svg viewBox="0 0 24 24" width="32" height="32" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"><path d="M5 13l4 4L19 7"/></svg>
        </div>
        <div style="font-size:1.5em;font-weight:800;color:{t['text']};">{s['title']}</div>
        <div style="font-size:0.94em;color:{t['textSec']};">{s['subtitle']}</div>
      </div>
      <!-- Inset Grouped Standard Table -->
      <div style="background:{t['card']};border:1px solid {t['borderSoft']};border-radius:18px;overflow:hidden;">
        <div style="padding:13px 16px;display:flex;align-items:center;justify-content:space-between;border-bottom:1px solid {t['borderSoft']};">
          <div>
            <div style="font-size:0.78em;color:{t['textSec']};">{s['refLabel']}</div>
            <div class="ltr-code" style="font-size:1.05em;font-weight:700;">PP-261217-VAPBBK</div>
          </div>
          <div style="color:{t['primary']};font-weight:700;font-size:0.88em;">{s['copy']}</div>
        </div>
        <div style="padding:13px 16px;border-bottom:1px solid {t['borderSoft']};">
          <div style="font-size:0.78em;color:{t['textSec']};">{s['payLabel']}</div>
          <div style="font-size:0.92em;margin-top:2px;">{s['payCod']}</div>
        </div>
        <div style="padding:13px 16px;">
          <div style="font-size:0.78em;color:{t['textSec']};">{s['nextTitle']}</div>
          <div style="font-size:0.92em;font-weight:700;margin-top:3px;">1. {s['s1']} · 2. {s['s2']} · 3. {s['s3']}</div>
        </div>
      </div>
      <div style="margin-top:auto;display:flex;flex-direction:column;gap:9px;padding-bottom:16px;">
        <div style="height:52px;border-radius:14px;background:{t['primary']};color:#fff;font-weight:700;display:flex;align-items:center;justify-content:center;">{s['ctaPrimary']}</div>
        <div style="height:48px;border-radius:14px;background:{t['card']};border:1px solid {t['border']};color:{t['text']};font-weight:700;display:flex;align-items:center;justify-content:center;">{s['ctaSecondary']}</div>
        <div style="height:40px;color:{t['textSec']};font-weight:700;display:flex;align-items:center;justify-content:center;">{s['ctaHomeFull']}</div>
      </div>
    </div>
    """

# C6: Pure Pets Atelier Confirmation Sanctuary (Synthesis Winner)
def build_c6(t, s, copied=False, paid=False, ax5=False):
    pay_copy = s["payPaid"] if paid else s["payCod"]
    pay_pill = s["paidPill"] if paid else s["codPill"]
    pay_icon = SVG_CARD if paid else SVG_CASH
    pay_tint = t["success"] if paid else t["primary"]
    pay_soft = t["successSoft"] if paid else t["primarySoft"]
    copy_bg = t["successSoft"] if copied else t["primarySoft"]
    copy_fg = t["success"] if copied else t["primary"]
    copy_border = t["successBorder"] if copied else t["primaryBorder"]
    copy_icon = SVG_CHECK if copied else SVG_COPY
    copy_text = s["copied"] if copied else s["copy"]

    return f"""
    <!-- Open Atmospheric Rose-Porcelain Wash (Zero Box-in-Box!) -->
    <div style="position:absolute;top:0;left:0;right:0;height:248px;background:{t['roseHero']};pointer-events:none;"></div>
    <div style="flex:1;padding:6px 20px 10px;display:flex;flex-direction:column;gap:12px;position:relative;z-index:2;overflow:hidden;">
      <!-- Sculpted Medallion + Editorial Confirmation Crown -->
      <div style="display:flex;flex-direction:column;align-items:center;text-align:center;gap:5px;padding-top:2px;">
        {emblem_svg(t, size=78 if not ax5 else 62, show_paw=True)}
        <div style="font-size:{'1.56em' if not ax5 else '1.25em'};font-weight:900;line-height:1.12;color:{t['text']};margin-top:4px;">{s['title']}</div>
        <div style="font-size:{'0.95em' if not ax5 else '0.88em'};color:{t['textSec']};line-height:1.3;">{s['subtitle']}</div>
      </div>

      <!-- Unified Authoritative Order Receipt Card -->
      <div style="background:{t['card']};border:1px solid {t['border']};border-radius:22px;box-shadow:{t['shadow']};overflow:hidden;display:flex;flex-direction:column;">
        <!-- Tap-Anywhere Reference Strip -->
        <div style="padding:13px 15px 12px;display:flex;align-items:center;justify-content:space-between;gap:10px;flex-wrap:{'wrap' if ax5 else 'nowrap'};">
          <div style="min-width:0;flex:1;">
            <div style="font-size:0.78em;font-weight:700;color:{t['textSec']};">{s['refLabel']}</div>
            <div class="ltr-code" style="font-size:{'1.14em' if not ax5 else '0.96em'};font-weight:800;color:{t['text']};margin-top:2px;word-break:break-all;">PP-261217-VAPBBK</div>
          </div>
          <div style="padding:8px 13px;min-height:38px;border-radius:12px;background:{copy_bg};border:1px solid {copy_border};color:{copy_fg};font-weight:700;font-size:0.86em;display:flex;align-items:center;gap:5px;flex-shrink:0;">
            {copy_icon}<span>{copy_text}</span>
          </div>
        </div>

        <!-- Confirmed Model-Truth Snapshot Strip (Total + Items + Payment Badge) -->
        <div style="margin:0 14px;padding:9px 12px;border-radius:13px;background:{t['porcelain']};display:flex;align-items:center;justify-content:space-between;gap:8px;flex-wrap:wrap;">
          <div style="display:flex;align-items:center;gap:8px;">
            <span style="font-size:0.80em;font-weight:700;color:{t['textSec']};">{s['totalLabel']}</span>
            <span class="ltr-code" style="font-size:0.96em;font-weight:800;color:{t['text']};">245.00 QAR</span>
          </div>
          <span style="font-size:0.78em;font-weight:700;color:{pay_tint};background:{pay_soft};padding:3px 9px;border-radius:999px;">{s['itemsBadge']} · {pay_pill}</span>
        </div>

        <!-- Payment Truth Row -->
        <div style="padding:11px 15px 13px;display:flex;align-items:center;gap:11px;">
          <div style="width:38px;height:38px;border-radius:12px;background:{pay_soft};border:1px solid {t['borderSoft']};color:{pay_tint};display:flex;align-items:center;justify-content:center;flex-shrink:0;">{pay_icon}</div>
          <div style="flex:1;min-width:0;">
            <div style="font-size:0.78em;font-weight:700;color:{t['textSec']};">{s['payLabel']}</div>
            <div style="font-size:0.90em;line-height:1.32;color:{t['text']};margin-top:1px;">{pay_copy}</div>
          </div>
        </div>
      </div>

      <!-- Pixel-Locked Architectural Journey Card -->
      <div style="background:{t['card']};border:1px solid {t['border']};border-radius:22px;padding:13px 14px 12px;box-shadow:{t['shadow']};display:flex;flex-direction:column;gap:8px;">
        <div style="display:flex;align-items:baseline;justify-content:space-between;gap:8px;padding:0 4px;">
          <div style="font-size:1.10em;font-weight:800;color:{t['text']};">{s['nextTitle']}</div>
          <div style="font-size:0.78em;color:{t['textSec']};">{s['nextSub']}</div>
        </div>
        {fixed_rail_journey(t, s, compact=True)}
        <div style="background:{t['porcelain']};border-radius:11px;padding:7px 10px;display:flex;align-items:center;gap:7px;font-size:0.79em;color:{t['textSec']};line-height:1.3;">
          <span style="flex-shrink:0;">{SVG_INFO}</span><span>{s['hint']}</span>
        </div>
      </div>
    </div>
    {dock_buttons(t, s, stacked_secondary=ax5)}
    """

JOBS = [
    ("C1-wax-seal-ticket-ar-light", lambda: wrap_page(build_c1(THEMES["light"], STRINGS["ar"]), THEMES["light"], "ar", 1.0, "C1 · R1")),
    ("C2-editorial-ribbon-ar-light", lambda: wrap_page(build_c2(THEMES["light"], STRINGS["ar"]), THEMES["light"], "ar", 1.0, "C2 · R1")),
    ("C3-care-passport-ar-light", lambda: wrap_page(build_c3(THEMES["light"], STRINGS["ar"]), THEMES["light"], "ar", 1.0, "C3 · R2")),
    ("C4-bento-folio-ar-light", lambda: wrap_page(build_c4(THEMES["light"], STRINGS["ar"]), THEMES["light"], "ar", 1.0, "C4 · R2")),
    ("C5-minimal-control-ar-light", lambda: wrap_page(build_c5(THEMES["light"], STRINGS["ar"]), THEMES["light"], "ar", 1.0, "C5 · R3")),
    ("C6-atelier-sanctuary-ar-light", lambda: wrap_page(build_c6(THEMES["light"], STRINGS["ar"]), THEMES["light"], "ar", 1.0, "C6 · R3")),
    # Matrix variants for C6 (Dark, LTR, Paid, Copied, AX5)
    ("C6-atelier-sanctuary-ar-dark", lambda: wrap_page(build_c6(THEMES["dark"], STRINGS["ar"]), THEMES["dark"], "ar", 1.0, "C6 · Dark")),
    ("C6-atelier-sanctuary-en-light", lambda: wrap_page(build_c6(THEMES["light"], STRINGS["en"], paid=True), THEMES["light"], "en", 1.0, "C6 · EN Paid")),
    ("C6-atelier-sanctuary-ar-copied", lambda: wrap_page(build_c6(THEMES["light"], STRINGS["ar"], copied=True), THEMES["light"], "ar", 1.0, "C6 · Copied")),
    ("C6-atelier-sanctuary-ar-ax5", lambda: wrap_page(build_c6(THEMES["light"], STRINGS["ar"], ax5=True), THEMES["light"], "ar", 1.28, "C6 · AX5")),
]

from PIL import Image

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
    print(f"Rendered {png_path.name} (786x1704)")
