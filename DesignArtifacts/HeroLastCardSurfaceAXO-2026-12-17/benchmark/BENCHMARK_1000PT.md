# AXIOM OMEGA 1.3.0 — 1,000-Point Comparative Benchmark (Hero Last Card Surface, Colors & Borders)

- **Schema:** `axiom.ui-intelligence/1` (10 groups × 5 criteria × 20 pts = 1,000 pts max)
- **Target:** ONLY the last card in `HomeLivingCompanionSurface` (`discoveryQuickActionRail` + `HomeHeroRailCellPressStyle`) in `Pure Pets Users IOS/Pure Pets/MainApp/ModrenAppVC/SwiftUIHome/Views/HomeView.swift`
- **Baseline Source SHA-256:** `97a38b58bace2459f71401ee64fdd1e2fae440b211a5f734152f6d0a79233dd5`
- **Candidate Source SHA-256:** `beb7f6770047c1bf9d8eb6b3bf094a3ab74d84946ec2ad8fd57a119bb5400bb4`
- **Target Certification Verdict:** **`BLOCKED / UNVERIFIED`** — **Xcode build/test: NOT RUN — reserved for the user.**

## Summary Ledger

| Evidence Scope | Criteria | Max Points | Baseline Observed | Candidate Observed | Status |
|---|---:|---:|---:|---:|---|
| **Verified (brief, source, 6 concepts, 9 rendered PNGs, WCAG contrast math, static tests, 0-finding AXIOM audit, digests)** | 33 / 50 | 660 | 440 / 660 | **646 / 660** | Verified locally |
| **Unverified (Xcode build, physical iPhone/iPad runtime, live Dark/Light switch, VoiceOver hardware pass, spring press physics)** | 17 / 50 | 340 | `null` | `null` | **BLOCKED / UNVERIFIED** |
| **Combined 1,000-Point Certification Total** | 50 / 50 | 1,000 | `null` | **`null` (646/660 verified; 340 pts pending hardware)** | **NOT CERTIFIED** |

## Verified Improvements
- **Visual Hierarchy & Subordination (`visual.hierarchy`, `visual.color`):** Removed the competing `ppSoftRose @ 45%` wash and flat `ppSurfaceBorder` frame; introduced a warm-alabaster ceramic canvas (`ppElevatedSurface` → `ppBackground` Light; `ppElevatedSurface` → `ppSurface` Dark) so the primary rose-blushed order card above unambiguously owns focal priority.
- **Tri-Chromatic Harmony & Border Craft (`visual.craft`, `brand.fidelity`, `theme.darkMode`):** Added per-bay radial chromatic mists (`5.5%` Light / `12%` Dark), frosted category-tinted ceramic medallions (`0.09 → 0.03` Light / `0.12 → 0.06` Dark vertical accent glaze with `0.8pt` directional accent rim), directional ceramic outer bezel + `0.75pt` white inner top rim, and neutral tapered vertical dividers.
- **WCAG AA Contrast & Hygiene (`access.contrast`, `engineering.regression`):** Verified every Light & Dark label (`>= 12.9:1`) and icon-on-medallion pair (`>= 4.58:1`) programmatically in `axiom_hero_last_section_static_test.py` (**4/4 PASS**); `apex_living_passport_omega_static_test.py` (**8/8 PASS**); AXIOM `audit-source` (**0 findings**); zero changes outside the bottom hero card.
- **Blocked / Unverified (`17` criteria, `340 pts`):** Native Xcode build, physical device visual inspection, live press feel, and VoiceOver hardware pass remain **`UNVERIFIED (null)`**.
