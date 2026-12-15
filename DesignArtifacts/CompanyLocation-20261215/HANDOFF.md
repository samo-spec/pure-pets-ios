# Headquarters map redesign

Implemented in Pure Pets Users iOS on 15 December 2026.

The selected direction is C1, Destination card. Six compositions across three rounds were rendered in Arabic and English. Independent review selected C1. The selected HTML states cover Arabic, English, dark appearance, larger text and route failure. These are composition studies using a schematic map, with no native capture claim.

## Source change

Only `Pure Pets/MainApp/Helpers/CompanyLocationVC.m` was edited for the runtime application. The baseline and proposed snapshot are retained in this directory.

- One flat, bounded destination card with Beiruti title/address.
- Filled opaque Open in Maps configuration and quiet route preview.
- Full-width tappable phone value with LTR isolation, Support and Share.
- My Location moved onto the map.
- Hidden idle status, loading indicator, route result/error status and VoiceOver announcements.
- Scrollable body with normal pinned actions and a compact-height fallback that places actions inside scrolling.
- Adaptive button wrapping, dark semantic colors, one 44-point back/close control and accessible escape.
- Removed ambient glow loops, repeated glass cards and nonfunctional handle.
- Preserved coordinate, phone, all six callbacks, support route, sharing popover and Google Maps/web fallback.
- Added defensive JSON container checks and a duplicate-preview guard without changing the request contract.

The independent reviewer identified a compact-landscape footer budget issue, a title-swipe/scroll conflict and transformed map padding. All three corrections were reviewed in source at SHA-256 `eee4edc08f8b25ed7fe0331880549c3737f9ff3805e5c3618bd3bb11160651cf`.

## Verification boundary

Source review, action wiring, SDK header compatibility inspection and git diff whitespace checks completed. The source analyzer's three lexical hints and their dispositions are in verification.json.

Xcode build/test was NOT RUN and remains reserved for the user. Native Google map framing/attribution, font layout, iOS 26 button rendering, live routes, permissions, VoiceOver, gesture interruption and device performance remain unverified.

The formal AXIOM portfolio schema and authenticated certification gates have not passed. No benchmark score or production certification is claimed.

## Files for review

- comparison.png contains all six Arabic concepts.
- c1-en.png through c6-en.png contain English concepts.
- selected-states.png contains the refined state comparisons.
- prototypes.html and selected.html are local composition studies.
- decision.json records selection and tradeoffs.
- verification.json records source checks and pending native scenarios.
- CompanyLocationVC.baseline.m preserves the original source.
- CompanyLocationVC.proposed.m matches the implemented source.

Runtime source SHA-256 is `eee4edc08f8b25ed7fe0331880549c3737f9ff3805e5c3618bd3bb11160651cf`. Unrelated existing worktree edits were preserved.

## Screenshot layout correction
The live screenshot showed the card compressed to a narrow vertical strip. Raised the safe-area preferred width constraint priority from 750 to 999 so label wrapping and the height cap cannot collapse the card width. Width remains bounded at 520pt for iPad. Source change only; native runtime verification pending.
Current source SHA256: 5383bd0ea374434f6ac9c0dc268fb325f10e4a40c8da6f5b9b62168ea176fb96; proposed snapshot refreshed.
