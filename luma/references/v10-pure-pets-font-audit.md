# LUMA — Pure Pets font and typography authority audit

Observed by **read-only** source inspection on 2026-11-15. This is source evidence, not a rendered font test. The underlying app source remains untouched.

## Sources of truth

| Surface | Source inspected | Existing brand authority |
|---|---|---|
| Consumer iOS | `Pure Pets IOS/Pure Pets/AppManager.m` and `GM.m` | `UIFont fontWithName` on `Beiruti-Medium`, `Beiruti-Bold`, `Beiruti-Black`, `Beiruti-Regular`; use actual local token/font helpers |
| Consumer Android | `Pure Pets Android/app/src/main/java/com/purepets/purepets/ui/theme/Type.kt` | Compose `Beiruti` family maps `beiruti_regular`, `beiruti_medium`, `beiruti_bold`; twelve Material 3 type roles |
| Consumer Android theme | `Pure Pets Android/app/src/main/java/com/purepets/purepets/ui/theme/Theme.kt` | `PurePetsTheme` binds `Typography` and semantic colors. A density wrapper currently multiplies font scale by `1.08f`; preserve pending actual accessibility tests |
| Pro Android | `Pure Pets Pro Android/app/src/main/java/com/example/ui/theme/Type.kt` | `BeirutiFontFamily`, `PPBrandFont`, `AdminType` and source-authorized `JetBrainsMonoFamily` for specialized roles |
| V9-derived analyzer | V10 `src/analyzers/typography.mjs` | Generic Apple defaults are `SF Pro` and `SF Arabic`; never treat those as Pure Pets fonts |

## Contract applied in V10

1. **Always inspect and use current project `Type.kt`, `PPBrandFont` or iOS font utilities before making layout/typography changes.** No global Roboto/SF replacement.
2. Consumer Android lacks a separately bundled `Beiruti-SemiBold` mapping in its observed `Type.kt`. Pro Android maps `FontWeight.SemiBold` to `beiruti_medium` and heavier weights to `beiruti_bold`. These are current contracts to preserve unless source evidence and product approval justify a change.
3. New Android UI must inherit the current brand `MaterialTheme.typography` or `PPBrandFont`, `sp` units, logical start/end, responsive Arabic word shaping, mixed-number isolation, large-text reflow, TalkBack and theme modes.
4. V10's `audit_android_compose_source` accepts explicit `expectedFont: "Beiruti"` after verifying live source. It flags overt system-font substitution and unit/localization hazards but cannot prove all font usage.
5. V10's `validate_android_ux_contract` requires a live typography source and font family in each Android screen contract. It structurally blocks incomplete contracts; it never independently certifies rendered output.
6. For optical Arabic-Latin calibration, supply explicit measured brand parameters. Do not use V9's carried-over generic SF defaults for a Pure Pets target.
7. Verify iOS and Android visually with actual device samples: Regular/Medium/Bold; RTL and LTR; numbers and currency; diacritics; long text and truncation; light/dark; 1.0×, 1.5×, 2.0× font scale; device and screen-width differences.

## Findings and risk state

- **Confirmed:** Beiruti is the app's brand typography family in all inspected source surfaces.
- **Confirmed:** Android theme uses an extra font-scale multiplier; this is **not** a confirmed defect, but it requires large-type and overflow evidence.
- **Confirmed:** Weight-to-resource mappings differ by platform/app; avoid inventing nonexistent font files or mechanically assuming full iOS/Android visual equivalence.
- **Unverified:** Actual device glyph bounding boxes, clipping, font fallback, ligature shaping, TalkBack order and performance. They cannot be passed solely by this plugin audit.

No app font resource, binary, theme, Info.plist, Gradle configuration or design token was edited.
