import {
  assertSafeRelativePath,
  errorMessage,
  hasSubstantiveText,
  hasText,
  isRecord,
  isSha256,
  readRegularFile,
  readRegularJson,
  sameStringSet,
  sha256Bytes,
} from "../evidence/primitives.mjs";
import { INTERNAL_IDENTITY, VERSION, VISIBLE_IDENTITY } from "./identity.mjs";

export const SOURCE_EVIDENCE_SCHEMA_VERSION = "8.0";
export const SOURCE_AUTHORITIES = Object.freeze([
  "target-source",
  "behavior-ledger",
  "route-owner",
  "design-token",
  "localization",
  "approved-asset",
  "product-requirement",
]);

const BUNDLE_KEYS = Object.freeze(["schemaVersion", "identity", "targetBinding", "evidence"]);
const IDENTITY_KEYS = Object.freeze(["internal", "visible", "version"]);
const TARGET_KEYS = Object.freeze([
  "runId",
  "promptSha256",
  "subjectSha256",
  "repositoryCommit",
  "worktreeSha256",
]);
const ENTRY_KEYS = Object.freeze([
  "id",
  "authority",
  "path",
  "sha256",
  "bytes",
  "locator",
  "excerptSha256",
  "observation",
]);
const LOCATOR_KEYS = Object.freeze(["startLine", "endLine"]);

function exactKeys(value, expected, label, errors) {
  if (!isRecord(value)) {
    errors.push(`${label} must be an object`);
    return false;
  }
  if (!sameStringSet(Object.keys(value), expected)) {
    errors.push(`${label} fields must be exactly: ${expected.join(", ")}`);
    return false;
  }
  return true;
}

export function validateTargetBinding(value, errors = [], label = "targetBinding") {
  if (!exactKeys(value, TARGET_KEYS, label, errors)) return false;
  if (!hasText(value.runId, 256)) errors.push(`${label}.runId is required`);
  for (const field of ["promptSha256", "subjectSha256", "worktreeSha256"]) {
    if (!isSha256(value[field])) errors.push(`${label}.${field} must be SHA-256`);
  }
  if (!hasText(value.repositoryCommit, 256)) errors.push(`${label}.repositoryCommit is required`);
  return errors.length === 0;
}

export function validateSourceEvidenceRecords(value, errors = [], label = "sourceEvidence") {
  if (!Array.isArray(value) || value.length < 1 || value.length > 256) {
    errors.push(`${label} must contain 1..256 source records`);
    return new Set();
  }
  const ids = new Set();
  for (const [index, entry] of value.entries()) {
    const item = `${label}[${index}]`;
    if (!exactKeys(entry, ENTRY_KEYS, item, errors)) continue;
    if (!hasText(entry.id, 256) || ids.has(entry.id)) errors.push(`${item}.id must be present and unique`);
    else ids.add(entry.id);
    if (!SOURCE_AUTHORITIES.includes(entry.authority)) errors.push(`${item}.authority is unsupported`);
    try {
      assertSafeRelativePath(entry.path, `${item}.path`);
    } catch (error) {
      errors.push(errorMessage(error));
    }
    if (!isSha256(entry.sha256)) errors.push(`${item}.sha256 must be SHA-256`);
    if (!Number.isSafeInteger(entry.bytes) || entry.bytes < 1) errors.push(`${item}.bytes must be a positive safe integer`);
    if (!exactKeys(entry.locator, LOCATOR_KEYS, `${item}.locator`, errors)) continue;
    const start = entry.locator?.startLine;
    const end = entry.locator?.endLine;
    if (!Number.isInteger(start) || !Number.isInteger(end) || start < 1 || end < start || end - start > 399) {
      errors.push(`${item}.locator must contain a bounded 1-based line range`);
    }
    if (!isSha256(entry.excerptSha256)) errors.push(`${item}.excerptSha256 must be SHA-256`);
    if (!hasSubstantiveText(entry.observation)) errors.push(`${item}.observation must be substantive, non-placeholder reasoning`);
  }
  return ids;
}

function validIdentity(value, errors) {
  if (!exactKeys(value, IDENTITY_KEYS, "identity", errors)) return false;
  const valid = value.internal === INTERNAL_IDENTITY
    && value.visible === VISIBLE_IDENTITY
    && value.version === VERSION;
  if (!valid) errors.push("source evidence identity does not match NextGen V8");
  return valid;
}

function excerptFor(buffer, locator) {
  const text = buffer.toString("utf8").replaceAll("\r\n", "\n");
  if (text.includes("\u0000")) throw new Error("source evidence must be UTF-8 text without NUL bytes");
  const lines = text.split("\n");
  if (locator.endLine > lines.length) throw new Error(`line range ends at ${locator.endLine}, but file has ${lines.length} lines`);
  return lines.slice(locator.startLine - 1, locator.endLine).join("\n");
}

export async function verifySourceEvidenceRecords(evidenceRoot, records) {
  const errors = [];
  validateSourceEvidenceRecords(records, errors);
  const resolved = [];
  if (errors.length) return { valid: false, resolved, resolvedIds: [], errors };
  for (const [index, entry] of records.entries()) {
    const label = `sourceEvidence[${index}]`;
    try {
      const file = await readRegularFile(evidenceRoot, entry.path, { maximumBytes: 8 * 1024 * 1024 });
      if (file.sha256 !== entry.sha256) errors.push(`${label} file hash mismatch`);
      if (file.bytes !== entry.bytes) errors.push(`${label} byte count mismatch`);
      const excerpt = excerptFor(file.buffer, entry.locator);
      const excerptSha256 = sha256Bytes(Buffer.from(excerpt, "utf8"));
      if (excerptSha256 !== entry.excerptSha256) errors.push(`${label} excerpt hash mismatch`);
      resolved.push({
        id: entry.id,
        authority: entry.authority,
        path: file.relativePath,
        sha256: file.sha256,
        bytes: file.bytes,
        locator: { ...entry.locator },
        excerptSha256,
      });
    } catch (error) {
      errors.push(`${label}: ${errorMessage(error)}`);
    }
  }
  return {
    valid: errors.length === 0 && resolved.length === records.length,
    resolved,
    resolvedIds: resolved.map((entry) => entry.id),
    errors,
  };
}

export async function verifySourceEvidenceBundle(input) {
  const errors = [];
  if (!isRecord(input) || !hasText(input.evidenceRoot, 8192) || !hasText(input.bundlePath, 1024)) {
    return {
      valid: false,
      structurallyValid: false,
      sourceResolved: false,
      targetBindingVerified: false,
      workflowEligible: false,
      targetCertified: false,
      requiresExpectedBinding: true,
      errors: ["verifySourceEvidenceBundle requires evidenceRoot and bundlePath"],
    };
  }
  let file;
  try {
    file = await readRegularJson(input.evidenceRoot, input.bundlePath);
  } catch (error) {
    return {
      valid: false,
      structurallyValid: false,
      sourceResolved: false,
      targetBindingVerified: false,
      workflowEligible: false,
      targetCertified: false,
      requiresExpectedBinding: true,
      errors: [errorMessage(error)],
    };
  }
  const bundle = file.value;
  if (!exactKeys(bundle, BUNDLE_KEYS, "source evidence bundle", errors)) {
    return {
      valid: false,
      structurallyValid: false,
      sourceResolved: false,
      targetBindingVerified: false,
      workflowEligible: false,
      targetCertified: false,
      requiresExpectedBinding: true,
      errors,
    };
  }
  if (bundle.schemaVersion !== SOURCE_EVIDENCE_SCHEMA_VERSION) errors.push("source evidence bundle schemaVersion must be 8.0");
  validIdentity(bundle.identity, errors);
  const declaredBindingErrors = [];
  validateTargetBinding(bundle.targetBinding, declaredBindingErrors);
  errors.push(...declaredBindingErrors);
  const bindingErrors = [];
  let targetBindingVerified = false;
  if (input.expectedBinding !== undefined) {
    const expected = input.expectedBinding;
    validateTargetBinding(expected, bindingErrors, "expectedBinding");
    for (const field of TARGET_KEYS) {
      if (bundle.targetBinding?.[field] !== expected?.[field]) {
        bindingErrors.push(`source evidence targetBinding.${field} mismatch`);
      }
    }
    targetBindingVerified = declaredBindingErrors.length === 0 && bindingErrors.length === 0;
  }
  const report = await verifySourceEvidenceRecords(input.evidenceRoot, bundle.evidence);
  errors.push(...report.errors);
  const structurallyValid = errors.length === 0;
  const sourceResolved = report.valid === true;
  const allErrors = [...errors, ...bindingErrors];
  const valid = structurallyValid && bindingErrors.length === 0;
  return {
    valid,
    structurallyValid,
    sourceResolved,
    targetBindingVerified,
    workflowEligible: valid && sourceResolved && targetBindingVerified,
    targetCertified: false,
    requiresExpectedBinding: true,
    expectedBindingProvided: input.expectedBinding !== undefined,
    workflowBlockers: targetBindingVerified
      ? []
      : [input.expectedBinding === undefined
        ? "An exact host-supplied expectedBinding is required for workflow eligibility"
        : "The declared target binding does not exactly match the host-supplied expectedBinding"],
    proofBoundary: "CURRENT_FILE_HASH_AND_EXCERPT_RESOLUTION_ONLY_EXPECTED_BINDING_REQUIRED_FOR_WORKFLOW",
    bundleSha256: file.sha256,
    bundleBytes: file.bytes,
    targetBinding: bundle.targetBinding,
    resolvedIds: report.resolvedIds,
    evidence: report.resolved,
    errors: allErrors,
  };
}
