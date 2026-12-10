# Provenance Plate — Native Design Specification

## Identity / overview

- Keep the existing header, UIKit back ownership, ScrollView, safe-area action and persistent app tab bar.
- One warm-porcelain identity plate: 112pt pet portrait, large Beiruti name, species/breed taxonomy and age. Use logical leading/trailing layout.
- A separate owner-reported detail surface contains only birth date and sex, with an explicit “owner-reported / not veterinarian verified” source note.
- Private fields retain their existing loading, retry and not-added states.
- Edit passport and Preview what you will share are grouped as two equal secondary controls; stack them at accessibility text sizes.
- View care records remains the existing 52pt primary bottom action.
- No change to the Care page or its store.

## Share preview

- Preserve the exact rendered UIImage as the preview and activity-sheet payload.
- Present a balanced document with portrait and identity text in one row, a restrained brand accent, and a clear owner-reported provenance footer.
- Below it, show a concise dynamic summary of the included identity fields and a distinct private-data boundary.
- No field toggles, QR code, public link, invented identifier, travel credential, or additional share fields.
- Open the existing native UIActivityViewController only after validating the same owner session and using the current preview UIImage.

## System and behavior

- Palette: existing PP semantic colors only: ppBackground, ppSurface, ppWarmPorcelain, ppSurfaceBorder, ppTextPrimary, ppTextSecondary, ppPrimary.
- Typography: existing Beiruti roles; no hard-coded UI copy.
- Spacing: 20pt screen margin, 18–22pt surface padding, 12pt action gap; continuous corner geometry consistent with existing PP tokens.
- Motion: short native crossfade for local page changes; no motion under Reduce Motion.
- RTL/LTR: semantic leading/trailing, locale-aware existing date formatter, and bidi-isolated mixed-script taxonomy values.
- Accessibility: semantic buttons, 44pt minimum secondary targets, 52pt primary action, deliberate reading order, scroll/reflow through AX5.
- Performance: reuse the portrait UIImage, avoid duplicate renderer work on share-sheet tap, no timers, no extra network work or dependencies.
