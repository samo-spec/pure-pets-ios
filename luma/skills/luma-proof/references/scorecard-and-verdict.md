# Fixed 1000-point scorecard and verdict

Require 100/100 in every dimension with no averaging or compensation: creative/product specificity, UI craft, UX/seamlessness, native behavior, motion, animation, accessibility, RTL/localization/adaptation, resilience/performance/engineering, and evidence integrity/handoff. A mandatory `FAIL`, `UNVERIFIED`, or `BLOCKED` locks the result.

A declared criterion status is necessary but not sufficient. `measuredDesignClaimsConsistent` must be true and `measurementErrors` must be empty, so no declared appearance, contrast, distinctness, RTL, or frame-pacing claim contradicts what was computed from the artifacts. Measurement is a floor: it establishes that the claims are not false, never that the design is good. That judgement remains the independent reviewer's.

Return this object only when every required current target gate passes:

```json
{
  "identity": "luma",
  "visibleIdentity": "LUMA",
  "certified": true,
  "score": 1000,
  "allDimensionsFull": true,
  "reviewUnlocked": true,
  "targetHashesCurrent": true,
  "independentAttestationsValid": true
}
```

For every other result, set `certified` and `reviewUnlocked` to `false`, list stale/failed/blocked/unverified criteria, and name the next target evidence. Do not equate package quality, controlled visual fixtures, benchmark results, or a past target with current-target certification. Apple Design Award caliber remains an internal ambition only.
