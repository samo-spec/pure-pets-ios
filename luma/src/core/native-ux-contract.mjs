import {
  assertSafeRelativePath,
  hasText,
  isRecord,
  isSha256,
  sameStringSet,
} from "../evidence/primitives.mjs";

export const NATIVE_UX_CLAIM_STATUSES = Object.freeze([
  "observed",
  "inferred",
  "unknown",
]);

export const NATIVE_UX_SAFETY_STATUSES = Object.freeze([
  "pass",
  "fail",
  "unverified",
]);

export const NATIVE_UX_VERIFICATION_METHODS = Object.freeze([
  "source-audit",
  "contract-test",
  "unit-test",
  "integration-test",
  "ui-test",
  "native-runtime",
  "assistive-technology-runtime",
  "manual-attested-review",
]);

const CLAIM_STATUS_SET = new Set(NATIVE_UX_CLAIM_STATUSES);
const SAFETY_STATUS_SET = new Set(NATIVE_UX_SAFETY_STATUSES);
const VERIFICATION_METHOD_SET = new Set(NATIVE_UX_VERIFICATION_METHODS);
const VERIFICATION_STATUS_SET = new Set(["verified", "unverified"]);
const PLATFORM_SET = new Set(["ios", "ipados", "macos", "watchos", "tvos", "visionos"]);
const PLACEHOLDER_PATTERN = /^(?:x+|tbd|todo|n\/?a|none|unknown|placeholder|lorem(?: ipsum)?|same as above|filler|test)[.!?]*$/iu;

function domainDefinition(label, requiredClaims, requiredSafetyChecks, options = {}) {
  return Object.freeze({
    label,
    requiredClaims: Object.freeze([...requiredClaims]),
    requiredSafetyChecks: Object.freeze([...requiredSafetyChecks]),
    allowsNotApplicable: options.allowsNotApplicable === true,
  });
}

export const NATIVE_UX_DOMAIN_CONTRACTS = Object.freeze({
  taskFrequencyRisk: domainDefinition(
    "Task, frequency, context, and risk",
    [
      "primaryTaskAndOutcome",
      "frequencyUrgencyAndContext",
      "errorConsequenceAndRecoveryPriority",
    ],
    [
      "dominantOutcomeIsUnambiguous",
      "frequencyShapesInteractionCost",
      "errorCostHasRecovery",
    ],
  ),
  navigationPresentationDismissalRestoration: domainDefinition(
    "Navigation, presentation, dismissal, and restoration",
    [
      "entryRouteAndNavigationOwner",
      "presentationIdentityAndOwner",
      "backDismissalAndUnsavedData",
      "deepLinkAndRestorationContinuity",
    ],
    [
      "singleNavigationOwner",
      "singlePresentationOwner",
      "systemBackAndDismissalPreserved",
      "unsavedDataProtected",
      "restorationPathDefined",
    ],
  ),
  ownershipAsync: domainDefinition(
    "State ownership and asynchronous work",
    [
      "stateOwnerAndLifetime",
      "asyncOwnerAndCancellation",
      "listenerOwnershipAndStaleResults",
      "repeatedInputAndIdempotency",
    ],
    [
      "singleStateOwner",
      "singleAsyncOwner",
      "cancellationAndLifecycleStopDefined",
      "staleResultsRejected",
      "repeatedInputIsSafe",
    ],
  ),
  focusKeyboardInput: domainDefinition(
    "Focus, keyboard, and input modalities",
    [
      "focusOwnerAndInitialFocus",
      "keyboardAvoidanceSubmitAndDismissal",
      "errorAndPresentationFocusRestoration",
      "touchKeyboardVoiceAndSwitchPaths",
    ],
    [
      "focusOrderDefined",
      "keyboardDoesNotObscureActions",
      "errorFocusAndReturnFocusDefined",
      "alternateInputPathAvailable",
    ],
  ),
  scrollSelection: domainDefinition(
    "Scrolling, selection, and position continuity",
    [
      "stableIdentityAndSelectionOwner",
      "scrollPositionOwnership",
      "refreshLanguageAndRestorationContinuity",
    ],
    [
      "stableDomainIdentity",
      "scrollContinuityDefined",
      "selectionRestorable",
    ],
    { allowsNotApplicable: true },
  ),
  touchErgonomicsSystemGesturesSafeAreas: domainDefinition(
    "Touch ergonomics, system gestures, and safe areas",
    [
      "platformTargetsAndHitRegions",
      "systemGestureCoexistence",
      "safeAreasBarsAndSystemChrome",
      "customGestureAlternatives",
    ],
    [
      "platformTargetAndHitRegionPass",
      "gestureAlternativeAvailable",
      "systemEdgeGesturesPreserved",
      "interactiveContentRespectsSafeAreas",
    ],
  ),
  adaptiveReflowDynamicTypeAX5: domainDefinition(
    "Adaptive reflow and Dynamic Type through AX5",
    [
      "compactRegularAndMultitaskingReflow",
      "dynamicTypeThroughAX5",
      "longContentKeyboardAndOrientation",
      "hierarchyAndActionPriorityPreservation",
    ],
    [
      "reflowsWithoutClippingOrOverlap",
      "ax5ActionsRemainReachable",
      "longContentRemainsOperable",
      "orientationAndMultitaskingCovered",
    ],
  ),
  accessibilitySemanticsFocus: domainDefinition(
    "Accessibility semantics, focus, and alternate input",
    [
      "namesValuesTraitsAndActions",
      "readingOrderAndGrouping",
      "focusAnnouncementsErrorsAndRecovery",
      "voiceControlSwitchControlKeyboardAndNonColor",
    ],
    [
      "semanticControlsOrCompleteCustomSemantics",
      "readingOrderIsIntentional",
      "accessibilityFocusRestorationDefined",
      "meaningDoesNotDependOnColor",
      "alternateInputsRemainReachable",
    ],
  ),
  rtlMixedScript: domainDefinition(
    "RTL, mixed-script content, and locale behavior",
    [
      "logicalLayoutAndReadingOrder",
      "mixedScriptIsolationAndLocaleFormatting",
      "directionalSymbolsGesturesAndMotion",
      "liveLanguageChangeAndStateContinuity",
    ],
    [
      "logicalDirectionsUsed",
      "mixedScriptContentProtected",
      "directionalAssetsAndTransitionsReviewed",
      "rtlAndLtrTaskParity",
    ],
  ),
  feedbackPermissionsRecovery: domainDefinition(
    "Feedback, permissions, destructive actions, and recovery",
    [
      "processingSuccessAndFailureFeedback",
      "permissionAndPrivacyContext",
      "destructiveConfirmationUndoAndDataLoss",
      "offlineErrorAndRetryRecovery",
    ],
    [
      "processingPreventsDuplicateActions",
      "permissionsAreContextualAndHonest",
      "destructiveRecoveryIsDefined",
      "errorsHaveReachableRecovery",
    ],
  ),
  nativeComponentsDesignTokensDarkContrast: domainDefinition(
    "Native components, source-bound tokens, dark mode, and contrast",
    [
      "nativeComponentChoicesAndExceptions",
      "designTokenOwnership",
      "darkModeAndIncreasedContrast",
      "materialsReduceTransparencyAndAppearanceFallbacks",
    ],
    [
      "nativePrimitivesPreferredWhenSemanticsFit",
      "tokensAreSourceBound",
      "darkModeIsCovered",
      "increasedContrastIsCovered",
      "reduceTransparencyFallbackIsCovered",
    ],
  ),
});

export const NATIVE_UX_DOMAINS = Object.freeze(Object.keys(NATIVE_UX_DOMAIN_CONTRACTS));

export const CRITICAL_NATIVE_UX_DOMAINS = Object.freeze(
  NATIVE_UX_DOMAINS.filter((domain) => !NATIVE_UX_DOMAIN_CONTRACTS[domain].allowsNotApplicable),
);

const TOP_LEVEL_KEYS = Object.freeze(["schemaVersion", "target", "sourceEvidence", "domains"]);
const TARGET_KEYS = Object.freeze(["id", "platform", "deploymentTarget"]);
const SOURCE_EVIDENCE_KEYS = Object.freeze(["id", "path", "sha256", "bytes", "locator", "observation"]);
const DOMAIN_KEYS = Object.freeze(["applicability", "claims", "safetyChecks", "verification", "notApplicable"]);
const CLAIM_KEYS = Object.freeze(["status", "value", "evidenceIds", "reasoning"]);
const SAFETY_KEYS = Object.freeze(["status", "evidenceIds", "observation"]);
const VERIFICATION_KEYS = Object.freeze(["status", "method", "evidenceIds", "observation"]);
const NOT_APPLICABLE_KEYS = Object.freeze(["reason", "evidenceIds", "reachabilityEvidenceIds"]);

function push(errors, condition, message) {
  if (!condition) errors.push(message);
}

function exactKeys(value, expected, label, errors) {
  push(errors, isRecord(value), `${label} must be an object`);
  if (!isRecord(value)) return false;
  push(errors, sameStringSet(Object.keys(value), expected), `${label} fields must be exactly: ${expected.join(", ")}`);
  return sameStringSet(Object.keys(value), expected);
}

function normalizedText(value) {
  return String(value ?? "")
    .toLocaleLowerCase("en")
    .replace(/[^\p{L}\p{N}]+/gu, " ")
    .trim();
}

function hasSubstantiveText(value, maximumLength = 4096, minimumLength = 24) {
  if (!hasText(value, maximumLength) || value.length < minimumLength || PLACEHOLDER_PATTERN.test(value)) return false;
  const tokens = value.match(/[\p{L}\p{N}]+/gu) ?? [];
  const significantCharacters = (value.match(/[\p{L}\p{N}]/gu) ?? []).length;
  return significantCharacters >= 12 && (tokens.length >= 3 || significantCharacters >= 20);
}

function hasMeaningfulIdentifier(value, maximumLength = 256) {
  return hasText(value, maximumLength)
    && value.length >= 3
    && !PLACEHOLDER_PATTERN.test(value)
    && /[\p{L}\p{N}]/u.test(value);
}

function validateEvidenceIds(value, label, sourceIds, errors, unresolvedEvidenceIds, options = {}) {
  const minimum = options.minimum ?? 1;
  const maximum = options.maximum ?? 32;
  push(errors, Array.isArray(value), `${label} must be an array`);
  if (!Array.isArray(value)) return [];
  push(errors, value.length >= minimum && value.length <= maximum,
    `${label} must contain ${minimum}..${maximum} evidence IDs`);
  push(errors, new Set(value).size === value.length, `${label} must contain unique evidence IDs`);
  value.forEach((id, index) => {
    push(errors, hasMeaningfulIdentifier(id), `${label}[${index}] must be a meaningful bounded ID`);
    if (hasMeaningfulIdentifier(id) && !sourceIds.has(id)) {
      errors.push(`${label}[${index}] references unknown source evidence ${id}`);
      unresolvedEvidenceIds.add(id);
    }
  });
  return value;
}

function validateSourceEvidence(value, errors) {
  push(errors, Array.isArray(value) && value.length > 0, "sourceEvidence must contain at least one source record");
  if (!Array.isArray(value)) return new Set();
  const ids = new Set();
  value.forEach((entry, index) => {
    const label = `sourceEvidence[${index}]`;
    if (!exactKeys(entry, SOURCE_EVIDENCE_KEYS, label, errors)) return;
    push(errors, hasMeaningfulIdentifier(entry.id), `${label}.id must be a meaningful bounded identifier`);
    if (hasMeaningfulIdentifier(entry.id)) {
      push(errors, !ids.has(entry.id), `${label}.id must be unique`);
      ids.add(entry.id);
    }
    try {
      assertSafeRelativePath(entry.path, `${label}.path`);
    } catch (error) {
      errors.push(error instanceof Error ? error.message : String(error));
    }
    push(errors, isSha256(entry.sha256), `${label}.sha256 must be a lowercase SHA-256 digest`);
    push(errors, Number.isSafeInteger(entry.bytes) && entry.bytes > 0,
      `${label}.bytes must be a positive safe integer`);
    push(errors, hasText(entry.locator, 1024) && entry.locator.length >= 3 && !PLACEHOLDER_PATTERN.test(entry.locator),
      `${label}.locator must identify a bounded source region`);
    push(errors, hasSubstantiveText(entry.observation, 4096),
      `${label}.observation must be substantive source evidence`);
  });
  return ids;
}

function validateTarget(value, errors) {
  if (!exactKeys(value, TARGET_KEYS, "target", errors)) return;
  push(errors, hasMeaningfulIdentifier(value.id, 512), "target.id must be a meaningful bounded identifier");
  push(errors, PLATFORM_SET.has(value.platform), "target.platform must be a supported native Apple platform");
  push(errors, typeof value.deploymentTarget === "string" && /^\d+(?:\.\d+){1,2}$/u.test(value.deploymentTarget),
    "target.deploymentTarget must be a dotted numeric Apple deployment target");
}

function validateClaim(value, label, sourceIds, errors, blockers, unresolvedEvidenceIds, repeatedClaimValues) {
  if (!exactKeys(value, CLAIM_KEYS, label, errors)) return;
  push(errors, CLAIM_STATUS_SET.has(value.status), `${label}.status must be observed, inferred, or unknown`);
  validateEvidenceIds(value.evidenceIds, `${label}.evidenceIds`, sourceIds, errors, unresolvedEvidenceIds);

  if (value.status === "observed") {
    push(errors, hasSubstantiveText(value.value), `${label}.value must be substantive observed UX evidence`);
    push(errors, value.reasoning === null, `${label}.reasoning must be null for an observed claim`);
  } else if (value.status === "inferred") {
    push(errors, hasSubstantiveText(value.value), `${label}.value must be a substantive UX inference`);
    push(errors, hasSubstantiveText(value.reasoning), `${label}.reasoning must explain the evidence-bound inference`);
  } else if (value.status === "unknown") {
    push(errors, value.value === null, `${label}.value must be null when the claim is unknown`);
    push(errors, hasSubstantiveText(value.reasoning), `${label}.reasoning must explain why the claim remains unknown`);
    blockers.push(`${label}:unknown`);
  }

  if (["observed", "inferred"].includes(value.status) && hasSubstantiveText(value.value)) {
    const normalized = normalizedText(value.value);
    const labels = repeatedClaimValues.get(normalized) ?? [];
    labels.push(label);
    repeatedClaimValues.set(normalized, labels);
  }
}

function validateSafetyCheck(value, label, sourceIds, errors, blockers, unresolvedEvidenceIds) {
  if (!exactKeys(value, SAFETY_KEYS, label, errors)) return;
  push(errors, SAFETY_STATUS_SET.has(value.status), `${label}.status must be pass, fail, or unverified`);
  validateEvidenceIds(value.evidenceIds, `${label}.evidenceIds`, sourceIds, errors, unresolvedEvidenceIds);
  push(errors, hasSubstantiveText(value.observation), `${label}.observation must be substantive and evidence-bound`);
  if (["fail", "unverified"].includes(value.status)) blockers.push(`${label}:${value.status}`);
}

function validateVerification(value, label, sourceIds, errors, blockers, unresolvedEvidenceIds) {
  if (!exactKeys(value, VERIFICATION_KEYS, label, errors)) return;
  push(errors, VERIFICATION_STATUS_SET.has(value.status), `${label}.status must be verified or unverified`);
  push(errors, VERIFICATION_METHOD_SET.has(value.method), `${label}.method is not supported`);
  validateEvidenceIds(value.evidenceIds, `${label}.evidenceIds`, sourceIds, errors, unresolvedEvidenceIds);
  push(errors, hasSubstantiveText(value.observation), `${label}.observation must be substantive and evidence-bound`);
  if (value.status === "unverified") blockers.push(`${label}:unverified`);
}

function validateApplicableDomain({
  domain,
  value,
  definition,
  sourceIds,
  errors,
  blockers,
  unresolvedEvidenceIds,
  repeatedClaimValues,
}) {
  push(errors, value.notApplicable === null, `domains.${domain}.notApplicable must be null when applicable`);
  if (isRecord(value.claims)) {
    push(errors, sameStringSet(Object.keys(value.claims), definition.requiredClaims),
      `domains.${domain}.claims must contain exactly: ${definition.requiredClaims.join(", ")}`);
    for (const claim of definition.requiredClaims) {
      validateClaim(
        value.claims[claim],
        `domains.${domain}.claims.${claim}`,
        sourceIds,
        errors,
        blockers,
        unresolvedEvidenceIds,
        repeatedClaimValues,
      );
    }
  } else {
    errors.push(`domains.${domain}.claims must be an object`);
  }

  if (isRecord(value.safetyChecks)) {
    push(errors, sameStringSet(Object.keys(value.safetyChecks), definition.requiredSafetyChecks),
      `domains.${domain}.safetyChecks must contain exactly: ${definition.requiredSafetyChecks.join(", ")}`);
    for (const check of definition.requiredSafetyChecks) {
      validateSafetyCheck(
        value.safetyChecks[check],
        `domains.${domain}.safetyChecks.${check}`,
        sourceIds,
        errors,
        blockers,
        unresolvedEvidenceIds,
      );
    }
  } else {
    errors.push(`domains.${domain}.safetyChecks must be an object`);
  }
}

function validateNotApplicableDomain({
  domain,
  value,
  definition,
  sourceIds,
  errors,
  blockers,
  unresolvedEvidenceIds,
}) {
  push(errors, definition.allowsNotApplicable, `domains.${domain} is a critical native UX domain and cannot be not-applicable`);
  if (!definition.allowsNotApplicable) blockers.push(`domains.${domain}:not-applicable`);
  push(errors, isRecord(value.claims) && Object.keys(value.claims).length === 0,
    `domains.${domain}.claims must be empty when not-applicable`);
  push(errors, isRecord(value.safetyChecks) && Object.keys(value.safetyChecks).length === 0,
    `domains.${domain}.safetyChecks must be empty when not-applicable`);
  if (!exactKeys(value.notApplicable, NOT_APPLICABLE_KEYS, `domains.${domain}.notApplicable`, errors)) return;
  push(errors, hasSubstantiveText(value.notApplicable.reason),
    `domains.${domain}.notApplicable.reason must explain the source-backed absence`);
  validateEvidenceIds(
    value.notApplicable.evidenceIds,
    `domains.${domain}.notApplicable.evidenceIds`,
    sourceIds,
    errors,
    unresolvedEvidenceIds,
  );
  validateEvidenceIds(
    value.notApplicable.reachabilityEvidenceIds,
    `domains.${domain}.notApplicable.reachabilityEvidenceIds`,
    sourceIds,
    errors,
    unresolvedEvidenceIds,
  );
  if (value.verification?.status !== "verified") {
    errors.push(`domains.${domain}.verification must be verified before a not-applicable decision is accepted`);
    blockers.push(`domains.${domain}:not-applicable-unverified`);
  }
}

function malformedResult(message) {
  return {
    valid: false,
    structurallyValid: false,
    structurallyReadyForStudio: false,
    readyForStudio: false,
    sourceEvidenceResolved: false,
    targetBindingVerified: false,
    requiresSourceResolution: true,
    targetCertified: false,
    proofBoundary: "NATIVE_UX_CONTRACT_STRUCTURE_AND_EVIDENCE_REFERENCES_ONLY",
    coverage: 0,
    sourceEvidenceCount: 0,
    presentDomains: [],
    blockingDomains: [],
    blockingClaims: [],
    unresolvedEvidenceIds: [],
    domainResults: {},
    errors: [message],
  };
}

/**
 * Validates a target-specific native UX decision contract. This is a strict
 * structural and evidence-reference gate: it never resolves source bytes,
 * performs native runtime checks, or certifies a target on its own.
 */
export function validateNativeUXContract(contract) {
  if (!isRecord(contract)) return malformedResult("native UX contract must be an object");

  const errors = [];
  const blockers = [];
  const unresolvedEvidenceIds = new Set();
  const repeatedClaimValues = new Map();
  exactKeys(contract, TOP_LEVEL_KEYS, "native UX contract", errors);
  push(errors, contract.schemaVersion === "8.0", "schemaVersion must be 8.0");
  validateTarget(contract.target, errors);
  const sourceIds = validateSourceEvidence(contract.sourceEvidence, errors);

  const domains = isRecord(contract.domains) ? contract.domains : {};
  push(errors, isRecord(contract.domains), "domains must be an object");
  push(errors, sameStringSet(Object.keys(domains), NATIVE_UX_DOMAINS),
    `domains must contain exactly: ${NATIVE_UX_DOMAINS.join(", ")}`);

  const presentDomains = [];
  const domainResults = {};
  for (const domain of NATIVE_UX_DOMAINS) {
    const definition = NATIVE_UX_DOMAIN_CONTRACTS[domain];
    const value = domains[domain];
    const errorCountBefore = errors.length;
    const blockerCountBefore = blockers.length;
    if (!exactKeys(value, DOMAIN_KEYS, `domains.${domain}`, errors)) {
      domainResults[domain] = {
        applicability: null,
        structurallyComplete: false,
        blocking: true,
      };
      continue;
    }
    presentDomains.push(domain);
    push(errors, ["applicable", "not-applicable"].includes(value.applicability),
      `domains.${domain}.applicability must be applicable or not-applicable`);

    validateVerification(
      value.verification,
      `domains.${domain}.verification`,
      sourceIds,
      errors,
      blockers,
      unresolvedEvidenceIds,
    );

    if (value.applicability === "applicable") {
      validateApplicableDomain({
        domain,
        value,
        definition,
        sourceIds,
        errors,
        blockers,
        unresolvedEvidenceIds,
        repeatedClaimValues,
      });
    } else if (value.applicability === "not-applicable") {
      validateNotApplicableDomain({
        domain,
        value,
        definition,
        sourceIds,
        errors,
        blockers,
        unresolvedEvidenceIds,
      });
    }

    domainResults[domain] = {
      applicability: value.applicability,
      structurallyComplete: errors.length === errorCountBefore,
      blocking: blockers.length > blockerCountBefore,
    };
  }

  for (const [value, labels] of repeatedClaimValues) {
    if (labels.length > 1) {
      errors.push(`UX claim text is duplicated across distinct decisions (${labels.join(", ")}): ${value.slice(0, 80)}`);
    }
  }

  const blockingDomains = [...new Set(blockers.map((entry) => {
    const match = /^domains\.([^. :]+)/u.exec(entry);
    return match?.[1] ?? "contract";
  }))];
  const coverage = Number(((presentDomains.length / NATIVE_UX_DOMAINS.length) * 100).toFixed(2));
  const structurallyValid = errors.length === 0;
  const structurallyReadyForStudio = structurallyValid && blockers.length === 0 && coverage === 100;

  return {
    valid: structurallyValid,
    structurallyValid,
    structurallyReadyForStudio,
    readyForStudio: false,
    sourceEvidenceResolved: false,
    targetBindingVerified: false,
    requiresSourceResolution: true,
    targetCertified: false,
    proofBoundary: "NATIVE_UX_CONTRACT_STRUCTURE_AND_EVIDENCE_REFERENCES_ONLY",
    coverage,
    sourceEvidenceCount: sourceIds.size,
    presentDomains,
    blockingDomains,
    blockingClaims: [...new Set(blockers)],
    unresolvedEvidenceIds: [...unresolvedEvidenceIds],
    domainResults,
    errors,
  };
}

/** Turn an invented mechanism into explicit interaction obligations, not permission to replace owners. */
export function nativeUXObligationsForInvention(mechanism, platform = "ios") {
  return {
    mechanismId: mechanism.key ?? mechanism.id,
    stateOwner: mechanism.stateOwner,
    navigationOwner: mechanism.navigationOwner,
    integrationSeam: mechanism.integrationSeam,
    discoverability: platform === "android"
      ? "Expose a visible native control and equivalent TalkBack and keyboard action."
      : "Expose the primary action through a visible native control; any novel gesture has an equivalent VoiceOver and keyboard action.",
    adaptation: platform === "android"
      ? "Author Arabic RTL and English LTR ordering, mixed scripts, adaptive Compose reflow, and system font scaling."
      : "Author Arabic RTL and English LTR ordering, mixed scripts, compact and regular reflow, and Dynamic Type through AX5.",
    asynchronousWork: "Preserve the source owner, cancel work on lifecycle exit, reject stale results, and make retries idempotent.",
    fallback: mechanism.fallback,
    requiredEvidence: ["navigation-owner", "focus-and-keyboard", "accessible-actions", "rtl-ltr", "recovery", "availability"],
    runtimeVerified: false,
  };
}
