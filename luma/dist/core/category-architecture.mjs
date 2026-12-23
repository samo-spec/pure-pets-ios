import {
  CATEGORY_DIMENSIONS,
  categoryContractReport,
} from "../evidence/contract.mjs";
import { canonicalJson, isRecord } from "../evidence/primitives.mjs";

export const CATEGORY_ARCHITECTURE_SCOPE = "PACKAGE_ARCHITECTURE_ONLY";

export function expectedCategoryArchitecture() {
  return categoryContractReport();
}

function describeDifferences(candidate, expected) {
  const differences = [];
  if (!isRecord(candidate)) return ["candidate must be an object"];
  for (const field of [
    "dimensionCount",
    "criteriaCount",
    "internalPoints",
    "visiblePoints",
    "internalCriterionPoints",
    "visibleCriterionPoints",
    "exactCertificationOnly",
  ]) {
    if (candidate[field] !== expected[field]) differences.push(`${field} must be exactly ${expected[field]}`);
  }
  if (canonicalJson(candidate.identity) !== canonicalJson(expected.identity)) differences.push("NextGen V8 identity does not match the category contract");
  if (!Array.isArray(candidate.dimensions)) {
    differences.push("dimensions must be an array");
  } else {
    const expectedIds = CATEGORY_DIMENSIONS.map((dimension) => dimension.id);
    const actualIds = candidate.dimensions.map((dimension) => dimension?.id);
    if (canonicalJson(actualIds) !== canonicalJson(expectedIds)) differences.push("dimension identities or order differ from the fixed ten-dimension contract");
    for (const expectedDimension of expected.dimensions) {
      const actual = candidate.dimensions.find((dimension) => dimension?.id === expectedDimension.id);
      if (!actual) continue;
      if (canonicalJson(actual) !== canonicalJson(expectedDimension)) differences.push(`dimension differs from the fixed contract: ${expectedDimension.id}`);
    }
  }
  if (canonicalJson(candidate.requiredEvidenceKinds) !== canonicalJson(expected.requiredEvidenceKinds)) {
    differences.push("requiredEvidenceKinds differ from the fixed contract");
  }
  if (canonicalJson(candidate.requiredNativeEvidenceKinds) !== canonicalJson(expected.requiredNativeEvidenceKinds)) {
    differences.push("requiredNativeEvidenceKinds differ from the fixed contract");
  }
  if (canonicalJson(candidate) !== canonicalJson(expected) && differences.length === 0) {
    differences.push("candidate contains unknown, missing, or altered category architecture fields");
  }
  return differences;
}

export function compareCategoryCore(candidate = expectedCategoryArchitecture()) {
  const expected = expectedCategoryArchitecture();
  const differences = describeDifferences(candidate, expected);
  return {
    valid: differences.length === 0,
    architectureAligned: differences.length === 0,
    scope: CATEGORY_ARCHITECTURE_SCOPE,
    targetCertified: false,
    inventionSystem: {
      strategy: "task-aware bounded exploration",
      selection: "independent qualitative product judgment",
      synthesis: "compatible mechanisms with one state and navigation owner",
      metrics: "structural and pixel hints never measure artistic excellence",
      certification: "existing source, trust, visual, parity, and native proof remain authoritative",
    },
    targetStatus: "BLOCKED/UNVERIFIED until current target-bound native and trust evidence passes",
    awardClaim: false,
    expected,
    differences,
  };
}
