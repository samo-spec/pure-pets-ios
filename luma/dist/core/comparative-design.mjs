import { sha256Canonical } from "../evidence/primitives.mjs";

/** @type {Array<[string, RegExp, string]>} */
const challenges = [
  ["recovery", /retry|fail|offline|error|duplicate|undo|cancel|conflict|فشل|[إا]عاد[ةه]|تراجع|انقط[اع]|انقطاع|قطع الاتصال|تكر[را]|تتكرر|مكرر|تضاعف|مرتين|تكرار|خط[اأ]|بدون (?:شبك|اتصال|انترنت)|فقد الاتصال|حاول (?:مرة|مجدد)/iu,
    "Lose the response immediately after commit. Preserve ownership, the pending intention and a safe retry without duplicating the effect."],
  ["reading-order", /arabic|rtl|bidi|mixed.script|عربي|العربية|اتجاه/iu,
    "Use a long Arabic label with real mixed-script content. Trace focus, caret, logical navigation, wrapping and the one action at maximum text size."],
  ["direct-access", /voice\s*over|talkback|screen[ -]?reader|قار[ئىي]\s*(?:ال)?شاش[هة]|التعليق الصوتي|وصول صوتي|assistive|hidden|gesture|swipe|سحب|إيماء/iu,
    "Remove gestures and color. Walk from entry to the same result with assistive actions, focus restoration and an explicit escape."],
  ["continuity", /motion|spring|transition|interrupt|animation|حرك|انتقال/iu,
    "Reverse halfway, then background the app. Compare the final semantic state and focus with instant feedback and Reduce Motion."],
  ["reuse", /scroll|stutter|reuse|reorder|latency|image|memory|fps|تمرير|تقطيع/iu,
    "Reorder while a slow image completes. Prove that identity, focus, cancellation and the action stay attached to the intended item. Measure hitches on device."],
  ["entry", /keyboard|draft|attach|composer|text field|caption|إرفاق|مرفق|مسودة|لوحة المفاتيح/iu,
    "Dismiss and restore the keyboard while the draft changes. Preserve entered content, selection and any attached items across transitions."],
  ["priority", /dashboard|priority|urgent|alert|queue|triage|أولوية|تنبيه/iu,
    "Introduce a higher priority item mid-task. Compare immediate reordering with preserving the user's current target and deferred acknowledgment."],
];

const rounds = [
  ["diverge", "Remove the main friction by changing which decision comes first.", "Keep the order but move control to the object the user acts on."],
  ["challenge", "Eliminate a mode or context switch observed in the previous round.", "Design for the most expensive mistake first, then reconstruct the fast path."],
  ["resolve", "Remove the signature interaction and make the strongest standard alternative.",
    "Retain the mechanism only where it improves the observed failure. Change how state survives interruption."],
  ["repair", "Replace the remaining weakest transition with a reversible one.", "Remove the cost entirely by changing what the user needs to remember."],
  ["decide", "Try the smallest design that meets the unresolved constraint.", "Test the strongest remaining rival against the same disconfirming scenario."],
];

export function comparativeBrief(request, round, priorDiscoveries) {
  const fields = [request.primaryOutcome, request.purpose, ...request.constraints, ...request.preservedContracts];
  const previous = priorDiscoveries.slice(-3);
  const focus = new Map();
  for (const fact of [...previous].reverse().concat(fields)) {
    for (const [id, pattern, probe] of challenges) {
      if (pattern.test(String(fact).normalize("NFKC").replace(/\u0640|[\u064B-\u065F]/gu,"")) && !focus.has(id)) focus.set(id, { id, observedConstraint: fact, probe });
    }
  }
  // Keep the strongest three probes on the main path, but retain every
  // remaining risk for the reviewer instead of losing later matches.
  const [objective, a, b] = rounds[round - 1];
  const ordered = [...focus.values()].sort((a,b) => {
    if (a.observedConstraint !== b.observedConstraint) return 0;
    const offset = item => item.observedConstraint.search(challenges.find(([id]) => id === item.id)[1]);
    return offset(a) - offset(b);
  });
  const comparisonTests = [
    ["recovery","Decide which outcome can be shown before confirmation.","Uncertain or delayed response","Duplicate effects, lost intent or a false success"],
    ["continuity","Compare instant and animated feedback.","Reverse the action midway","A different state, lost focus or a second commit"],
    ["reading-order","Compare wrapping with structural reflow.","Longest mixed-script label at maximum text size","The action becomes unreachable or a value changes meaning"],
    ["direct-access","Compare a direct control with a shortcut.","Complete the task without a gesture","Any critical step has no alternative input"],
    ["reuse","Compare stable content with progressive updates.","Reorder while work is pending","An old result appears on another item"],
    ["entry","Compare one draft with separate editing modes.","Return from picking media after a keyboard change","The current content, selection or destination changes unexpectedly"],
    ["priority","Compare a stable queue with immediate reordering.","An urgent item arrives during a decision","An action targets the wrong item"],
  ];
  const experiments = comparisonTests.filter(([id]) => focus.has(id))
    .map(([id,contrast,scenario,rejectWhen]) => ({id,contrast,scenario,rejectWhen,evidence:focus.get(id).observedConstraint}));
  return {
    objective, round, contextDigest: sha256Canonical({request, round, priorDiscoveries}),
    decision: request.primaryOutcome, sourceEvidenceIds: [...request.sourceEvidenceIds],
    evidenceNeeded: round > 1 && !previous.length ? "Carry forward an observed failure or tradeoff before treating this as an adaptive round." : null,
    priorFindings: previous, probes: ordered.slice(0, 3), additionalRisks: ordered.slice(3), experiments,
    alternatives: [a,b],
    compare: [
      "Record the baseline steps, one decision that disappears, and the cost shifted elsewhere. Label predictions separately from observations.",
      "Sketch the reading order, primary action, first focus and error recovery without decorative treatment. Explain the role of whitespace, type and accent.",
      "Trace entry, loading, empty, success, failure and recovery through the actual owners. Eliminate options that invent data or require unapproved writes.",
      "Name a result that reverses your preference. Compare same-state renders and test the losing alternative under its strongest condition.",
    ],
    motionExperiment: {
      control: "No movement. Identify the state change the control already communicates.",
      intervention: "Animate only if it clarifies cause or continuity. Specify trigger, moving element, stable anchor, interruption and cancellation owner.",
      test: "Compare wrong actions, completion and frame pacing with the control. Check equivalent final state and focus with Reduce Motion and screen reader.",
    },
    outcome: "Record candidate, mechanism, loss, disconfirming test, measured observation or unknown, and the next unresolved decision.",
    rendering: request.capabilities.renderer && request.capabilities.imageInspection ? "COMPARE_MATCHED_CAPTURES" : "RENDER_REVIEW_PENDING",
  };
}
