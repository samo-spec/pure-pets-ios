---
name: luma-visual-lab
description: "Turn an available renderer into inspectable rendered evidence: capability preflight, baseline and candidate screenshot capture, responsive viewports, light and dark appearance, named reachable states, real pixel inspection, and visual-review-bundle assembly and file integrity inspection, not independent certification. Use whenever rendered images must be captured, compared, or looked at. For Android, review native device screenshots, font scaling and RTL rendered evidence. افحص لقطات الشاشة والبكسلات والتباين والمسافات والمحاذاة ومحاذاة النص في الوضعين الفاتح والداكن وقارن الصور."
---

# LUMA Visual Intelligence

Examine local text contrast, real gaps and optical alignment at the most demanding size. Follow the [LUMA review](../../references/luma-review.md) for the relevant checks.

Own the rendered-evidence path, not product implementation or certification. Turn an available renderer into inspectable before/after evidence; if no honest render path exists, report the exact blocker instead of silently substituting a text review.

## Preflight capabilities first

Call `plan_visual_validation` before capture with the real target and only capabilities available in the current host. Never assume that an MCP, Browser, Figma, image generator, renderer, screenshot utility, physical device, accessibility inspector, profiler, or logo asset exists because a request needs one.

- **Web:** prefer the available Browser for real DOM inspection, responsive viewport control, interaction, accessibility-tree checks, and screenshots. A local renderer is valid only if it produces the actual target surface.
- **iOS/iPadOS:** a connected physical device is required for native runtime, VoiceOver, motion, interruption, and performance evidence. Browser captures are supplementary decision-board evidence only; simulators and web previews do not close native gates.
- **External design/image tools:** Open Design, Figma, OpenArt, CreativeClaw, Context7, and similar integrations are optional only when the host exposes them and use is authorized. They are never a hidden dependency or substitute for the target render.

If a required capability is missing, return `BLOCKED/UNVERIFIED` with the smallest viable fallback and boundary.

## Capture a real visual review set

For redesign, capture the observed baseline before changes. Capture at least four candidate screenshots, all from real rendering, spanning:

- compact and regular viewports;
- Arabic RTL and English LTR when required;
- light and dark appearances;
- at least two named reachable states;
- critical long-content, loading/error/empty/disabled/recovery, and motion-equivalent states when they exist.

Inspect the pixels—not only HTML/source/DOM—at native scale and in a side-by-side comparison. Check three-second hierarchy, reading order, negative space, type density, semantic color pressure, touch-target balance, content clipping, safe-area behavior, reflow, RTL mirroring, and dark-mode intent. Use DOM/accessibility inspection as a complement, not as visual proof.

## Build and verify the bundle

Write a `8.0` Visual Review Bundle with actual PNG file paths, byte counts, SHA-256 hashes, viewport metadata, states, locales, directions, appearances, a declared independent reviewer, and the four required checks. Appearance-bearing evidence must be PNG: lossy JPEG chroma subsampling makes contrast and mirroring unreliable to measure, so it is refused. Each visual dimension cites verified capture IDs, normalized pixel regions, a substantive observation, and a retain/revise decision. Because this bundle contains still images, `motionChoreography` must remain `unverified`/`not-observable` with no cited region; validate runtime motion separately. Duplicate image hashes, zero-filled PNG pixel payloads, and redesign sets without a baseline-matched candidate cell fail. Call `verify_visual_review_bundle`.

The verifier decodes the pixels and computes, rather than accepts, these facts:

- **Appearance.** Mean relative luminance must agree with the declared `colorScheme`. A light-mode capture labelled dark is a factual contradiction.
- **Legibility.** Estimated foreground contrast must meet the WCAG AA text floor of 4.5:1.
- **Substance.** A flat colour field, a mostly transparent image, or fewer than three significant luminance populations cannot evidence composition or hierarchy.
- **Distinctness.** Every pair of captures must differ by a perceptual-hash margin. Re-encoding one screenshot so its SHA-256 changes no longer produces two captures.
- **Redesign delta.** In redesign mode the baseline-matched candidate must differ perceptually from the baseline.
- **RTL mirroring.** For a bilingual review, one state must be captured in both directions at the same viewport and appearance so the horizontal ink distribution can be compared. A relabelled LTR layout fails. A horizontally symmetric composition cannot evidence direction and is reported as such, so cite a directional state.

Use `npm run visual:assemble -- --root <directory>` with a `captures.json` descriptor to build and verify a bundle from real captures in one pass; it refuses to emit a bundle its own verifier would reject, and leaves reviewer observations as explicit templates for a human to replace.

Use `evidenceOrigin: "fixture"` for controlled tests. Use `evidenceOrigin: "target"` only for the intended user target, but treat the value as a declaration: the verifier returns at most `structuralVisualReady`. It always leaves `visualReady`, `targetProvenanceVerified`, `reviewerProvenanceVerified`, and `certificationEligible` false because this JSON carries no host-anchored capture-device or reviewer attestation. Cross-check `scope.platform` against the host-expected target device; without an external provenance chain, return `BLOCKED/UNVERIFIED` for visual workflow.

## Return a concise evidence handoff

Return the capability matrix, baseline availability, captured scenarios, before/after visual findings, responsive/RTL/accessibility observations, failed/blocked gates, the verified bundle result, and exactly which additional target proof remains. Never grade your own implementation as certified.

## Render-aware invention criticism

Call `evaluate_rendered_invention` with evidenceRoot, bundlePath and portfolioPath to obtain a file-bound pixel inspection packet. Inspect the actual images with an available image-capable model or a human; use the selected hypothesis and native source for implementation-fidelity judgment. Save the ten qualitative dimensions and visible regions in reviewPath, then call again. It checks PNG hashes/measurements and review bindings, not artistic truth. Motion/gesture/VoiceOver/performance remain unverified from stills. Correct concrete findings within the declared correction budget. See [invention-pipeline.md](../../references/invention-pipeline.md) for the exact review shape.

## LUMA lab integration

Use the Living Art Direction Studio mapping to inventory source-to-render regions and missing state/locale/theme captures. That mapping is structural: inspect real screenshot bytes with the existing Visual Lab bundle before making artistic judgments. Blind Arena reviews require separately held author mappings and an independent organizer.

## Native Android V10 lane

Read [Android-native V10 contract](../../references/android-native-category-contract.md). For Pure Pets Android, Beiruti is source-confirmed; inspect actual theme/font resources and never silently use SF Arabic/Roboto. Preserve Android Kotlin/Compose, Activity navigation, real Firebase and user-visible localization. Do not transfer Apple-specific runtime or AX5 proofs to Android.

Use real Android renders and native captures from supported tooling. Review compact/large, 1x/1.5x/2x font scale, RTL/LTR, light/dark, foldable/tablet as relevant, IME state and text clipping. Browser, mockups or unbound previews never certify Android runtime.

## V10 coordinated execution contract

Use plan_visual_validation for observed renderer/device capabilities and a scenario matrix tied to real routes/states. Capture same viewport/locale/appearance before and after when available. Use analyze_perceptual_saliency, review_living_art_direction and verify_visual_review_bundle for bounded image measures and source-to-region trace; evaluate_rendered_invention for file-bound qualitative review. For each defect name capture ID, region, observed symptom, likely source owner and correction; distinguish actual pixels from attribution hypotheses. Keep visual, accessibility-tree, motion and performance evidence separate.

## Sovereign — maximum task-appropriate creative standard

Use the strongest available host reasoning and relevant computational tools. For material design, demand genuinely different interaction architectures, product-specific signature mechanisms, optical composition, expressive accessible typography and adversarial comparative critique. Preserve explicit scope; narrow repairs and exact parity must not expand into redesign. State the platform in invention requests; keep model judgment advisory, distinguish declared review from authenticated proof, and never claim a perfect score without independent measured evidence.


## Absolute Omega operating contract

Capture real baseline and candidate renders for reachable states at compact and expanded widths, light/dark and Arabic RTL/English LTR. Record platform, device, capture time and candidate hash. Inspect meaningful pixel regions for clipping, spacing, alignment and contrast; flag flat, duplicated or stale screenshots. Never substitute generated mockups for actual app renders.

Use `luma_specialist_plan` to obtain the exact criteria for this role. For material delivery produce a distinct current JSON specialist evidence record with the canonical request digest, five unique criterion observations, current source evidence IDs and zero open defects. Submit all nine records through `luma_specialist_review`. This gate is advisory; independent target proof remains mandatory.
