export const INTERNAL_IDENTITY = "luma";
export const VISIBLE_IDENTITY = "LUMA";
export const VERSION = "1.0.0";
export const MCP_SERVER_IDENTITY = "luma-tools";

export const IDENTITY = Object.freeze({
  internal: INTERNAL_IDENTITY,
  visible: VISIBLE_IDENTITY,
  version: VERSION,
  plugin: INTERNAL_IDENTITY,
  package: INTERNAL_IDENTITY,
  cli: INTERNAL_IDENTITY,
  primarySkill: INTERNAL_IDENTITY,
  runtime: INTERNAL_IDENTITY,
  evidence: INTERNAL_IDENTITY,
  mcpServer: MCP_SERVER_IDENTITY,
});

export const IDENTITY_FIELDS = Object.freeze([
  "internal",
  "visible",
  "version",
  "plugin",
  "package",
  "cli",
  "primarySkill",
  "runtime",
  "evidence",
  "mcpServer",
]);

function isRecord(value) {
  return Boolean(value) && typeof value === "object" && !Array.isArray(value);
}

export function validateLumaIdentity(candidate) {
  const errors = [];
  if (!isRecord(candidate)) {
    return { valid: false, identity: { ...IDENTITY }, errors: ["identity must be an object"] };
  }

  for (const field of IDENTITY_FIELDS) {
    if (candidate[field] !== IDENTITY[field]) {
      errors.push(`${field} must be exactly ${IDENTITY[field]}`);
    }
  }

  return {
    valid: errors.length === 0,
    identity: { ...IDENTITY },
    errors,
  };
}

export function assertLumaIdentity(candidate) {
  const result = validateLumaIdentity(candidate);
  if (!result.valid) {
    throw new Error(`LUMA identity mismatch: ${result.errors.join("; ")}`);
  }
  return { ...IDENTITY };
}

export const validateNextGenV8Identity = validateLumaIdentity;
export const assertNextGenV8Identity = assertLumaIdentity;
