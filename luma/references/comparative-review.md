# Comparative UI review

## Work from one user decision

Freeze the prompt, target, content, acceptance scenarios, baseline revision, device, viewport and locale matrix before exploring. A comparison loses meaning if one candidate uses a shorter label or a faster response. Record a single task outcome and its most costly failure. Inspect the source owners and use stable identifiers.

1. **Diverge.** Create one option that changes the order of decisions and one that changes where the user acts. Trace the first visible action, focus, state owner and explicit completion. Keep the number of taps and the number of decisions separate.
2. **Challenge.** Pass actual observations to `prepare_invention_round` in `priorDiscoveries`. Inspect `execution.comparison.probes`, `additionalRisks` and the rejection tests in `experiments`. Generate two new mechanisms around the worst failure and the cost of switching context. State how each could lose. Do not count a renamed path or a palette variation as a new mechanism.
3. **Resolve.** Generate a stripped-down conventional control and a genuinely different alternative that addresses the observed tradeoff. Record the loss each imposes. If evidence is missing, list the exact observation still needed.

For a household care task, compare preventing a duplicate completion before the tap with making a mistaken completion recoverable immediately afterwards. A spinner cannot resolve ownership. Test two household members acting on the same item with a delayed response. Reject a mechanism that needs unsupported server state.

Render every serious candidate at the same viewport, state, content and scale. Inspect `similarPrototypes` at the prototype checkpoint. This perceptual hash warning is a reason to compare real pixels. It cannot decide originality. Hide the brand, compare the dominant anchor and reading order, and trace the primary action under long Arabic text and Dynamic Type. Check keyboard focus, VoiceOver or TalkBack, alternative actions, loading, empty, success, offline, cancellation and retry. Test rapid scrolling, reuse, reordering and delayed content. Record where a compact layout needs to reflow.

For each moving element compare instant feedback with movement. Identify what changes, what stays fixed, the triggering input and the state owner. Interrupt at 25%, 50% and 75%, reverse, leave the screen and resume. Record the resulting state, focus and duplicate effects. Preserve the same result and focus with Reduce Motion. Capture physical frame times at supported refresh rates. A screenshot can establish composition only.

## A separate 1,000-point scorecard

Run `npm run benchmark:ui -- rubric` for the exact ten groups and 50 criterion IDs. Each criterion has one required evidence kind and five anchors.

| Points | Observation |
| --- | --- |
| 0 | Demonstrated failure or a critical defect |
| 5 | Major gap with an unreliable workaround |
| 10 | Major limitation in a required scenario |
| 15 | Minor defect with successful task completion |
| 20 | No observed defect under the required scenarios |

Omit unverified rows. Missing evidence keeps the score null. Each row must record a different finding. A major or critical defect vetoes acceptance regardless of total. Preserve the comparison with its defect list. Keep these scores separate from the category certificate, Supreme cycle, package tests and universal claims.

## Evidence format

Use `npm run benchmark:ui -- check <root> <record.json>` for a local review. Paths are relative to the evidence root. This check never scores a run. Example of an incomplete record follows. Replace each hash with the actual 64-character digest.

```json
{
  "schema": "luma.ui-intelligence/1",
  "runId": "candidate-run",
  "engineVersion": "1.0.0",
  "engineSha256": "<LUMA source tree>",
  "contextSha256": "<frozen task and comparison inputs>",
  "revisionSha256": "<implemented source>",
  "artifacts": [
    {"id":"draft","type":"capture","state":"draft","direction":"rtl","textSize":"AX5","viewport":"1170x2532","path":"draft.png","sha256":"<capture>"}
  ],
  "findings": [
    {"id":"visual.hierarchy","points":15,"severity":"minor","observation":"The send control remains visible but competes with the attachment count.","refs":["draft"],"region":{"id":"draft","x":0.05,"y":0.7,"width":0.9,"height":0.2}}
  ]
}
```

Each artifact requires id, type, relative path and SHA-256. Reference actual PNGs for captures. Other artifacts are JSON with type, runId, revisionSha256 and a substantive observation. For source, runtime, build, tests, motion, performance and accessibility include a `raw` object with `path` and `sha256` of the original redacted source, log or trace. A separate observation references each distinct artifact. Use brief, source, review, manifest and runtime for their corresponding criteria. Additional required fields follow.

- `concepts` includes selectedId and 6–12 concepts with id, round, hypothesis, mechanism, cost, falsifier and an array of action steps in path.
- `motion` includes normal, reversed, cancelled, backgrounded and reduced. Each object has state and focus.
- `performance` includes refreshHz, p95FrameMs and frames. `build` includes scheme and exitCode. `tests` includes passed, failed and skipped.
- `accessibility` includes screenReader, alternateInput, largeText, rtl, ltr and mixedScript observations. Capture findings need a normalized region. Link both directions for bidirectionality and AX5 or 200% for enlarged text.
- `severity` is none, minor, major or critical. Include references to the relevant evidence and the exact behavior observed. A device log, video and independent observation remain necessary to establish what actually occurred.

## Paired review

Run `npm run benchmark:ui -- compare <root>` with an external `LUMA_HOST_TRUST_CONFIG` of purpose benchmark. Use the existing signed benchmark.json format and one physical-device pair in isolated sessions, with baseline 1.3.0 and plugin 1.0.0. Freeze the comparison inputs in the host subject hash. Each signed run output is its complete UI record. The independent grader binds it by setting the signed grade rationale to `luma.ui-intelligence/1/` followed by the SHA-256 of the output file. The older numeric grade is excluded. Both native-runtime and native-motion proof artifacts are signed JSON documents with kind and an outputs mapping from both run IDs to their output hashes. Anchor external keys and inspect the records before signing.

The reviewer judges actual usefulness and visual quality. Software validates file integrity, role separation, matching conditions and arithmetic. This observed comparison cannot issue a target certificate or authorize production. A regression fixture never supplies a real target score.
