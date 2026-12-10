# Pet Passport R2 — decision and visual review

Date: 2026-12-10. Surface: consumer iOS design mockup. Model switch: user said `ready`; current host is `gpt-6.1-sol`, with maximum reasoning requested. Model-effort attestation is unavailable.

## Deliverable and authority

Editable Figma: https://www.figma.com/design/ictG1UIagw5PwV4h3743qD?node-id=16-2

The R2 board contains eight 390 × 844 compositions: identity/care/share in Arabic and English, Arabic dark identity, and Arabic care-loading recovery. The original selected board (`9:144`) and six-concept lab are retained. The export `passport-r2-reviewed-board.png` is the current approval artifact. `share-concept-ar-reviewed.png` and `share-concept-en-reviewed.png` preserve an external design-proposal annotation for standalone review. Earlier `*-final.png` exports predate the reviewer corrections. All exported bytes and SHA-256 hashes are in `artifact-manifest.json`.

This is a design deliverable. It creates no app route, sharing endpoint, clinical workflow, or backend permission. The existing handoff's implementation approval boundary remains in force.

## Selected direction

Recommend P01 — Provenance Folio, with the user-confirmed hybrid personality. The pet's identity leads; the source accompanies each care entry. Warm porcelain, Beiruti typography and restrained PP color provide the emotional side; clear record ownership provides the practical side.

The initial concept's decorative vertical spine and three-page rail are reduced to explicit identity-to-care navigation. Documents remain a care-record kind; no unsupported standalone document vault is promised. This is a deliberate refinement of the P01 hypothesis, not proof that every originally proposed mechanism shipped.

| Candidate | Useful mechanism | Decision and tradeoff |
| --- | --- | --- |
| P01 Provenance Folio | Identity first, record source visible | Recommend; best fit for recognition plus honest care history. Reduce the heavy cover and badge density. |
| P02 Species Atlas | Species-aware organization | Preserve as a future conditional content rule; broad habitat/nutrition modules make this first view feel like a form index. |
| P03 Care Ledger | Chronological source labels | Borrow the source beside each entry; a history-first screen under-serves quick pet recognition. The old sample's clinical rows cannot establish real verified data. |
| P04 Identity Orbit | Portrait-centered discovery | Reject radial navigation for this flow: weaker reading order, discoverability and large-text adaptation. |
| P05 Pocket Fold | Identity/care spatial pairing | Reject literal page-fold composition on compact phones: narrow columns add text density and a gesture dependency. |
| P06 Share Lens | Preview before disclosure | Borrow the explicit preview; sharing alone is too narrow to organize the entire pet identity experience. Export remains a design proposal. |

The original concept-lab screenshot was inspected. P04–P06 individual exports are only 320 × 447 because the original board clips their lower regions; P01–P03 are 320 × 500. They are retained as imperfect historical evidence and do not establish a fair same-viewport rendered competition. No market-novelty claim or artistic certification follows from this comparison.

## Concrete corrections

1. Replaced the oversized dark cover with a compact warm identity folio. The dark appearance uses the live PP dark palette.
2. Enlarged ordinary text into 16–19pt roles and retained 14–15pt labels/captions; Beiruti is asserted for every text node in the R2 board.
3. Reused and repositioned the existing fictional vector portrait so ears/head fit. It is visibly sample content. An approved photographic pet portrait remains outstanding.
4. Removed the green verified treatment from the clinical empty state. Owner entries carry their source individually; clinical emptiness is stated in ordinary language.
5. Anchored 52pt primary actions at y=744 through 796. The 844pt mockups reserve bottom clearance and a separate home-indicator region.
6. Expanded secondary edit/view/back action text frames to 44pt height. Native hit testing remains unverified.
7. Changed the share headline from “Only what you choose” to “This is what you’ll share.” The fixed minimal preview has no field-selection controls, so it must not imply configurable selection.
8. Added a care-loading error composition that preserves pet identity and offers retry. Failed loading must not become “no records.”
9. Replaced implementation terminology about an issuer source with owner-facing language about records received from a veterinarian.
10. Corrected the dark cover's owner label from accent text at 4.445:1 to the existing PP secondary text color at 7.884:1.
11. Applied four separate-reviewer corrections: external proposed-sharing annotations; owner/nonclinical provenance inside the share card; removal of an ambiguous Arabic inline arrow; and owner-only privacy wording. See `REVIEWER_FINDINGS.md` for the review and follow-up boundary.

## Data and behavior specification

- Identity reads the existing `PPPetProfile` and owner-authorized fields. Public serialization continues to exclude `ownerPassport` and `ownerPassportBaseline`.
- Private passport fields remain under `UsersCol/{uid}/petProfiles/{petID}/privatePassport/owner`; there is no broad/public read proposal.
- Owner care entries and clinician-issued entries remain separate data sources. A client-written owner entry never gains verified provenance.
- Edit details must reuse the existing pet editor and its baseline/conflict behavior. “Add an owner entry” must reuse the existing owner-record editor. New UIKit host presentation must not duplicate Firebase ownership.
- Record-source labels are meaningful text for VoiceOver, not color-only distinctions. The clinical empty statement is shown only after successful loading of that source; loading/error states are independent.
- The share concept's allowlist is only name, species/category, breed and a rendered portrait. Private notes, care history, microchip/tag/registration, owner identifiers and metadata are excluded. The shown sample label is mockup-only content.
- Future sharing should produce an explicitly reviewed local payload through the platform share sheet. Do not invent public links, QR verification, a server-issued passport number or an official travel credential. Existing export feasibility and image authorization must be checked before implementation.
- A share sheet opening does not establish successful delivery. Cancellation returns to the preview without a success claim; private data remains excluded on every retry.
- Account/pet switches cancel obsolete requests and prevent stale private data from appearing under another pet. The preview must be regenerated from the current pet.

## Brand and layout contract

Palette verified against `Pure Pets/DesignFiles/PP/PPStyles/PurePets-DesignSystem.swift`: brand/action `CB2654`, warm `F7F1ED`, light background `F8F8F9`, light surface `FFFFFF`, light ink `2A1D21`, secondary `75666B`; dark background `0E0B0C`, surface `171214`, warm `2B2024`, ink `FFF8FA`, secondary `C2B4B9`, accent `E05A7E`.

`PPDesignTokens.h` supplies 20pt screen margins, 12/18/22pt corner roles, 44pt minimum actions and 52pt primary actions. The R2 file contains four local main components (button, placeholder portrait, RTL navigation, LTR navigation) and 22 instances. Library search found no PP passport composite, PP surface variable or Beiruti text style. Apple's kits remain excluded because their EULA is not accepted. No Figma AI generation credits were used.

Static color-pair calculations: `75666B/F7F1ED` 4.848:1; `75666B/F8F8F9` 5.114:1; `FFFFFF/CB2654` 5.324:1; corrected dark owner label `C2B4B9/2B2024` 7.884:1. These evaluate declared opaque palette pairs, not every antialiased rendered pixel.

## Adaptation and state requirements for implementation

- Mirror logical order and directional navigation for Arabic; preserve numeric/date semantics and natural Arabic shaping. Both languages are present in the design board; runtime localization keys are not added yet.
- Dynamic Type must grow row heights, stack the portrait/name and facts when necessary, and scroll content above the bottom action. Never shrink text to fit or let the fixed action cover content. AX5 and narrower-device renders are still required.
- Preserve the current UIKit/Objective-C host and existing SwiftUI editor boundaries. No architecture migration is proposed.
- Initial identity loading uses dimensionally stable placeholders; a missing portrait uses the approved neutral pet placeholder. Empty fields remain “Not added”; failed fields use retry rather than fabricated emptiness.
- An empty owner journal offers its existing add flow; an empty verified collection makes no medical or readiness judgment. A failed verified fetch retains independently loaded owner data.
- A pending save disables duplicate submission. Save failures retain edits; cross-device conflicts follow the existing manager baseline comparison. Authentication/blocked-account failures retain existing access enforcement.
- Motion should be limited to native navigation and causal state feedback; no parallax, perpetual shimmer, flip-book gesture or decorative spring. Reduce Motion uses immediate/crossfade state changes. Stills cannot verify motion.
- VoiceOver focus moves to the pushed screen title, source follows each record's identity, and share preview announces exclusions before the final action. These are acceptance requirements, not tested behavior.

## Verification boundary

Observed: connected Figma retrieval; eight editable mockups; original board preserved; actual PNG exports inspected; 309 editable descendants at the structural audit (148 text, 71 frames, 4 components, 49 ellipses, 22 instances, 15 rectangles); no whole-screen image fills; all text uses Beiruti; no text bounds outside the 390 × 844 screen frames at audit.

Not verified: native implementation, route wiring, interactive prototype behavior, iPhone runtime, AX5/reflow, compact devices, full dark matrix, VoiceOver, live sharing, motion, performance, independent signed proof. No build, tests, backend mutation or deployment ran.

The formal historical APEX checkpoint cannot advance with an empty phase-record list: it requests the missing inspection record even though the current user-confirmed phase is reasoning. Do not manufacture earlier records or request a redundant model switch to hide this. The current refinement can be reviewed as a design artifact; no implementation gate is claimed passed.

Status: suitable for user concept review, with the sample portrait and unverified behavior boundaries visible. Implementation still requires explicit approval and the requested medium coding model.
