# AXIOM OMEGA 1.3.0 — Design Decision Dossier (Hero Last Card Surface, Colors & Borders)

- **Target:** ONLY the last card in the Living Companion Hero (`discoveryQuickActionRail` + `HomeHeroRailCellPressStyle`) in `Pure Pets Users IOS/Pure Pets/MainApp/ModrenAppVC/SwiftUIHome/Views/HomeView.swift`
- **Baseline:** `baseline/current-hero-last-card.jpg` (heavy `ppSoftRose @ 45%` pink tray + uniform 100% `ppSurfaceBorder` frame competing visually with the lighter primary order card above)
- **Selected Direction:** **`H6` — Luminous Tri-Chromatic Ceramic Tray**

## 9-Specialist Verdict & 6-Mechanism Critique

1. **Hierarchy & Visual Subordination:** Eliminated the competing rose-pink wash (`ppSoftRose.opacity(0.45)`) from the bottom tray. Replaced it with a clean warm-alabaster ceramic gradient (`Color.ppElevatedSurface` → `Color.ppBackground` in Light; `Color.ppElevatedSurface` → `Color.ppSurface` in Dark) so the rose-blushed active order/search panel above unambiguously owns the focal hierarchy.
2. **Per-Bay Tri-Chromatic Harmony:** Each destination bay (**Stores / المتاجر**, **Services / الخدمات**, **Supplies / المستلزمات**) carries a whisper-soft `RadialGradient` mist (`5.5%` Light / `12%` Dark) centered behind its icon (`ppAccentText`, `ppCarePrimaryAction`/`ppCareAccent`, `ppMenuPetsAccent`) so Crimson, Deep Care Teal, and Warm Amber harmonize cleanly instead of clashing on a pink background.
3. **Frosted Category-Tinted Ceramic Medallions:** Upgraded the `44×44` icon badges from stark white squares to frosted ceramic plates (`Color.ppSurface` + subtle vertical `accent` glaze `0.09 → 0.03` Light / `0.12 → 0.06` Dark) with a directional accent hairline border (`0.8pt`, `top → bottom` fade) and whisper-soft tinted elevation shadow.
4. **Directional Ceramic Bezel & Dividers:** Replaced the uniform flat border with a directional `LinearGradient` bezel (`Color.ppSeparator.opacity(0.90)` → `Color.ppSurfaceBorder.opacity(0.55)` in Light; `Color.white.opacity(0.13)` → `Color.ppSurfaceBorder.opacity(0.55)` in Dark) paired with a crisp `0.75pt` top inner specular rim and neutral tapered vertical dividers (`Color.ppSeparator.opacity(0.88)` Light / `Color.white.opacity(0.12)` Dark).
5. **Verified WCAG AA Contrast (`>= 4.5:1`):**
   - Light labels on tray: `14.69:1` – `14.84:1`; Light icons on frosted medallions: Stores `4.63:1`, Services `5.50:1`, Supplies `4.88:1`.
   - Dark labels on tray: `12.93:1` – `14.19:1`; Dark icons on frosted medallions (`0.12` top glaze): Stores `4.58:1`, Services `5.87:1`, Supplies `7.72:1`.
   - Increased Contrast (`contrast == .increased`): snaps cleanly to solid `Color.ppSecondarySurface`, `1.5pt` `Color.ppTextPrimary` borders, zero translucent haloes.
6. **Comparative Elimination (`H1`–`H6`):**
   - `H1` (Tri-Tinted Porcelain + White Boxes): Good tray, white squares felt less cohesive than frosted glazed medallions.
   - `H2` (Recessed Ceramic Well): Clean neutral well, slightly cool/grey against Pure Pets' warm porcelain palette.
   - `H3` (Editorial Split-Bays): Double-boxed cards inside a card inside a hero felt busy.
   - `H4` (Velvet Plum Dock): Counterfactual dark polarity stole visual hierarchy from the primary order card above.
   - `H5` (Minimalist Alabaster Control): Clean and calm, lacked the subtle chromatic depth and ceramic top bezel of `H6`.
   - **`H6` (Winner):** Best balance of restraint, chromatic craft, Light/Dark elegance, and primary-panel subordination.
