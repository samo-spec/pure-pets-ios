// LUMA V8 Delight Intelligence: defend clarity and accessible non-motion equivalents.
import { isRecord } from "../evidence/primitives.mjs";

const txt = (value) => typeof value === "string" && value.trim().length >= 3 && value.length <= 2048;
const substantive = (value) => {
  if (!txt(value) || value.trim().length < 8 ||
      /^(?:unknown|tbd|todo|n\/?a|placeholder|none)$/iu.test(value.trim())) return false;
  const tokens = value.match(/[\p{L}\p{N}]+/gu) ?? [];
  return tokens.length >= 2;
};

/** @param {{ interaction?: any }} options */
export function planPurposefulDelight({ interaction } = {}) {
  if (!isRecord(interaction)) {
    return { valid: false, targetCertified: false, errors: ["interaction required"] };
  }
  const errors = [];
  for (const key of ["id", "trigger"]) {
    if (!txt(interaction[key])) errors.push(`${key} requires a bounded value`);
  }
  for (const key of ["userOutcome", "motion", "causalBenefit"]) {
    if (!substantive(interaction[key])) errors.push(`${key} must be a substantive, outcome-specific explanation`);
  }
  if (!["frequent", "occasional", "rare"].includes(interaction.frequency)) {
    errors.push("frequency must be frequent, occasional or rare");
  }
  if (typeof interaction.interruptible !== "boolean") errors.push("interruptible must be explicit");
  for (const key of ["reducedMotionEquivalent", "nonMotionFeedback", "accessibleAlternative"]) {
    if (typeof interaction[key] !== "string" || interaction[key].length > 2048) {
      errors.push(`${key} must be a bounded string`);
    }
  }
  if (errors.length) {
    return { valid: false, targetCertified: false, status: "BLOCKED/UNVERIFIED", errors };
  }

  const hazards = [];
  if (!substantive(interaction.reducedMotionEquivalent)) {
    hazards.push("Reduce Motion has no substantive equivalent state communication");
  }
  if (!substantive(interaction.nonMotionFeedback)) {
    hazards.push("Meaning is conveyed only through animation or a non-motion alternative is unspecified");
  }
  if (!substantive(interaction.accessibleAlternative)) {
    hazards.push("Assistive technology has no substantive equivalent action/outcome");
  }
  if (!interaction.interruptible) hazards.push("Animation cannot be safely interrupted or reversed");
  if (interaction.frequency === "frequent" && !substantive(interaction.measurementPlan)) {
    hazards.push("Frequent animation lacks a substantive repetition and performance measurement plan");
  }

  return {
    valid: true,
    decision: hazards.length ? "REVISE_OR_REMOVE" : "CANDIDATE_FOR_USER_TEST",
    hazards,
    candidateBenefit: interaction.causalBenefit,
    validationRequired: [
      "Measure repeat-use speed and task clarity",
      "Verify native Reduce Motion and VoiceOver behavior",
      "Observe physical-device interruption and frame pacing",
    ],
    usabilityVerified: false,
    performanceVerified: false,
    targetCertified: false,
    errors: [],
  };
}
