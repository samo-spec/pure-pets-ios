# Native UX evidence and acceptance

## Contract shape

The executable validator requires exactly:

- `schemaVersion`: `"8.0"`;
- `target`: `id`, supported Apple `platform`, and dotted numeric `deploymentTarget`;
- `sourceEvidence`: one or more evidence records;
- `domains`: exactly the eleven V8 native UX domains.

Each source-evidence record requires exactly:

- unique `id`;
- safe relative `path`;
- lowercase SHA-256 `sha256`;
- positive integer `bytes`;
- bounded source `locator`;
- substantive `observation`.

Recompute hashes after relevant source changes. A path without bytes, locator, observation, and current hash is a lead, not evidence.

## Claim discipline

Each applicable domain contains exactly its required claims and safety checks plus one verification block. Avoid a generic sentence copied across claims; the validator rejects duplicated claim text because different UX decisions need different evidence.

Claim statuses:

- `observed`: the evidence directly establishes the value; set `reasoning` to `null`.
- `inferred`: evidence supports a bounded conclusion; provide explicit reasoning.
- `unknown`: set `value` to `null`, explain why it is unknown, and keep it blocking.

Safety statuses:

- `pass`: current evidence supports the safety decision.
- `fail`: evidence establishes a defect or contradiction.
- `unverified`: no sufficient current evidence exists.

Verification requires `status`, a supported `method`, evidence IDs, and a substantive observation. Supported methods are:

- `source-audit`
- `contract-test`
- `unit-test`
- `integration-test`
- `ui-test`
- `native-runtime`
- `assistive-technology-runtime`
- `manual-attested-review`

Do not label source inspection as runtime or assistive-technology evidence.

## Not-applicable discipline

Only `scrollSelection` permits `not-applicable`. Its claims and safety checks must be empty; the decision needs a substantive reason, source evidence, reachability evidence, and verified domain verification. Every other domain is critical and cannot be waived.

## Evidence matrix

| Question | Minimum useful evidence | Runtime closure |
|---|---|---|
| Route and presentation ownership | Router, presenter, bridge, dismissal callbacks | Navigate, back, swipe-dismiss, deep link, restore |
| State and async ownership | State owner, service call, listener/task lifetime | Rapid input, cancellation, stale response, background/return |
| Focus and keyboard | Focus declarations, field order, keyboard layout path | Hardware/software keyboard, errors, present/dismiss, focus return |
| Scrolling and selection | Stable IDs, selection and scroll state owners | Insert/delete/refresh, locale change, restoration |
| Touch and safe areas | Control hierarchy, constraints/layout, gesture recognizers | Required devices/orientations, system edges, pointer/touch |
| AX5 and reflow | Adaptive layout branches and type styles | AX5, long Arabic/English, keyboard, rotation, multitasking |
| Accessibility | Native semantics or custom accessibility implementation | VoiceOver, Voice Control, Switch Control, keyboard |
| RTL and mixed scripts | Logical layout, formatters, directional assets | Arabic RTL and English LTR task parity, live language change |
| Permissions and recovery | Permission state machine, errors, retry/undo paths | First ask, deny, restrict, settings return, offline/retry |
| Appearance and native components | Component/token owners and fallbacks | Light/dark, increased contrast, Reduce Transparency |

## Proof boundary

`structurallyReadyForStudio: true` means the schema is valid, all domains are present, references are internally consistent, and no declared contract blocker remains. The synchronous validator always returns `readyForStudio: false`, `sourceEvidenceResolved: false`, and `targetBindingVerified: false`; even plausible hashes and byte counts may be invented until a filesystem resolver checks them against an exact host-supplied target binding.

The validator always leaves `targetCertified: false` and declares `NATIVE_UX_CONTRACT_STRUCTURE_AND_EVIDENCE_REFERENCES_ONLY`. Require independently resolved current source bytes, an exact host target binding, real runtime evidence for reachable behavior, and verification from `$luma-proof` before claiming acceptance.
