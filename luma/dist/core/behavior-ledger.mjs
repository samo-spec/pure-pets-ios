export const BEHAVIOR_DOMAINS = Object.freeze([
  "routesAndDeepLinks",
  "reachableStates",
  "rolesAndPermissions",
  "persistenceAndSchemas",
  "analytics",
  "backendContracts",
  "loading",
  "empty",
  "partial",
  "stale",
  "delayedAndReconnecting",
  "offline",
  "permissionDenied",
  "error",
  "retryAndRecovery",
  "cancellation",
  "debounce",
  "idempotency",
  "repeatedInput",
  "navigationOwnership",
  "stableIdentity",
  "accessibility",
  "rtlAndLocalization",
  "motionLifecycle",
  "uploads",
  "paging",
  "sorting",
  "filtering",
  "validation",
]);

export const LEDGER_STATUSES = Object.freeze([
  "pass",
  "authorized-change",
  "failed",
  "unverified",
  "not-applicable",
]);

export const VERIFICATION_METHODS = Object.freeze([
  "native-runtime",
  "unit-test",
  "integration-test",
  "ui-test",
  "contract-test",
  "accessibility-inspection",
  "rtl-inspection",
  "performance-profile",
  "source-audit",
  "manual-attested-review",
]);

const RUNTIME_DOMAINS = new Set([
  "reachableStates",
  "loading",
  "empty",
  "partial",
  "stale",
  "delayedAndReconnecting",
  "offline",
  "permissionDenied",
  "error",
  "retryAndRecovery",
  "cancellation",
  "repeatedInput",
  "accessibility",
  "rtlAndLocalization",
  "motionLifecycle",
]);

function isRecord(value) {
  return Boolean(value) && typeof value === "object" && !Array.isArray(value);
}

function hasText(value) {
  return typeof value === "string" && value.trim().length > 0;
}

function isSha256(value) {
  return typeof value === "string" && /^[a-f0-9]{64}$/i.test(value);
}

function push(errors, condition, message) {
  if (!condition) errors.push(message);
}

function validateSource(source, index, errors, sourceIds) {
  const label = `sources[${index}]`;
  push(errors, isRecord(source), `${label} must be an object`);
  if (!isRecord(source)) return;
  push(errors, hasText(source.id), `${label}.id is required`);
  push(errors, hasText(source.name), `${label}.name is required`);
  push(errors, hasText(source.kind), `${label}.kind is required`);
  push(errors, hasText(source.locator), `${label}.locator is required`);
  if (source.sha256 !== undefined) push(errors, isSha256(source.sha256), `${label}.sha256 must be SHA-256`);
  if (hasText(source.id)) {
    push(errors, !sourceIds.has(source.id), `${label}.id must be unique`);
    sourceIds.add(source.id);
  }
}

function validateSourceEvidence(evidence, label, sourceIds, errors) {
  push(errors, isRecord(evidence), `${label} must be an object`);
  if (!isRecord(evidence)) return;
  push(errors, hasText(evidence.sourceId) && sourceIds.has(evidence.sourceId), `${label}.sourceId must reference a named source`);
  push(errors, hasText(evidence.locator), `${label}.locator is required`);
  push(errors, hasText(evidence.observation), `${label}.observation is required`);
  if (evidence.sha256 !== undefined) push(errors, isSha256(evidence.sha256), `${label}.sha256 must be SHA-256`);
}

function validateTargetVerification(verification, domain, rowStatus, label, errors) {
  push(errors, isRecord(verification), `${label} must be an object`);
  if (!isRecord(verification)) return;
  push(errors, VERIFICATION_METHODS.includes(verification.method), `${label}.method is invalid`);
  push(errors, verification.status === rowStatus, `${label}.status must match the row status`);

  if (["pass", "authorized-change"].includes(rowStatus)) {
    push(errors, hasText(verification.evidenceId), `${label}.evidenceId is required for ${rowStatus}`);
    push(errors, hasText(verification.observation), `${label}.observation is required for ${rowStatus}`);
    if (RUNTIME_DOMAINS.has(domain)) {
      push(errors, verification.method !== "source-audit", `${label}.method cannot use source-audit for runtime behavior`);
    }
  } else {
    push(errors, hasText(verification.reason), `${label}.reason is required when status is not pass`);
  }
}

function validateRow(row, domain, index, sourceIds, errors, blockingRows) {
  const label = `contracts.${domain}[${index}]`;
  push(errors, isRecord(row), `${label} must be an object`);
  if (!isRecord(row)) return;
  push(errors, hasText(row.id), `${label}.id is required`);
  push(errors, hasText(row.requirement), `${label}.requirement is required`);
  push(errors, LEDGER_STATUSES.includes(row.status), `${label}.status is invalid`);

  const sourceEvidence = Array.isArray(row.sourceEvidence) ? row.sourceEvidence : [];
  push(errors, sourceEvidence.length > 0, `${label}.sourceEvidence must name at least one source observation`);
  sourceEvidence.forEach((item, evidenceIndex) => validateSourceEvidence(item, `${label}.sourceEvidence[${evidenceIndex}]`, sourceIds, errors));

  validateTargetVerification(row.targetVerification, domain, row.status, `${label}.targetVerification`, errors);
  if (row.status === "authorized-change") {
    const authorization = row.authorization;
    push(errors, isRecord(authorization), `${label}.authorization is required for authorized-change`);
    if (isRecord(authorization)) {
      push(errors, hasText(authorization.sourceId) && sourceIds.has(authorization.sourceId), `${label}.authorization.sourceId must reference a named source`);
      push(errors, hasText(authorization.locator), `${label}.authorization.locator is required`);
      push(errors, hasText(authorization.decision), `${label}.authorization.decision is required`);
      push(errors, hasText(authorization.evidenceId), `${label}.authorization.evidenceId is required`);
    }
  }
  if (row.status === "not-applicable") push(errors, hasText(row.reason), `${label}.reason is required for not-applicable`);
  if (["failed", "unverified"].includes(row.status)) blockingRows.push(`${domain}:${row.id || index}`);
}

export function validateBehaviorLedger(ledger) {
  const errors = [];
  const blockingRows = [];
  if (!isRecord(ledger)) {
    return {
      valid: false,
      structurallyValid: false,
      readyForProof: false,
      targetCertified: false,
      proofBoundary: "BEHAVIOR_LEDGER_STRUCTURE_ONLY",
      coverage: 0,
      requiredDomains: [...BEHAVIOR_DOMAINS],
      presentDomains: [],
      blockingRows,
      errors: ["ledger must be an object"],
    };
  }

  push(errors, ledger.schemaVersion === "8.0", "schemaVersion must be 8.0");
  push(errors, isRecord(ledger.scope), "scope must be an object");
  push(errors, hasText(ledger.scope?.target), "scope.target is required");
  push(errors, hasText(ledger.scope?.mode), "scope.mode is required");
  push(errors, hasText(ledger.scope?.platform), "scope.platform is required");

  const sources = Array.isArray(ledger.sources) ? ledger.sources : [];
  push(errors, sources.length > 0, "sources must contain at least one named source");
  const sourceIds = new Set();
  sources.forEach((source, index) => validateSource(source, index, errors, sourceIds));

  const contracts = isRecord(ledger.contracts) ? ledger.contracts : {};
  const unknownDomains = Object.keys(contracts).filter((domain) => !BEHAVIOR_DOMAINS.includes(domain));
  push(errors, unknownDomains.length === 0, `unknown behavior domains: ${unknownDomains.join(", ")}`);
  const presentDomains = [];
  for (const domain of BEHAVIOR_DOMAINS) {
    const rows = contracts[domain];
    if (!Array.isArray(rows) || rows.length === 0) {
      errors.push(`contracts.${domain} must contain at least one explicit row`);
      continue;
    }
    presentDomains.push(domain);
    const rowIds = new Set();
    rows.forEach((row, index) => {
      if (hasText(row?.id)) {
        push(errors, !rowIds.has(row.id), `contracts.${domain}[${index}].id must be unique within the domain`);
        rowIds.add(row.id);
      }
      validateRow(row, domain, index, sourceIds, errors, blockingRows);
    });
  }

  const coverage = Number(((presentDomains.length / BEHAVIOR_DOMAINS.length) * 100).toFixed(2));
  const valid = errors.length === 0;
  return {
    valid,
    structurallyValid: valid,
    readyForProof: valid && blockingRows.length === 0 && coverage === 100,
    targetCertified: false,
    proofBoundary: "BEHAVIOR_LEDGER_STRUCTURE_ONLY",
    coverage,
    requiredDomains: [...BEHAVIOR_DOMAINS],
    presentDomains,
    blockingRows,
    errors,
  };
}
