// LUMA: structural Android delivery contract, not native device proof.
export const ANDROID_UX_DOMAINS = Object.freeze([
  "navigation",
  "stateOwnership",
  "taskFlow",
  "states",
  "accessibility",
  "adaptiveLayout",
  "localization",
  "typography",
  "motion",
  "permissions",
  "verification",
]);

const record = (value) => Boolean(value) && typeof value === "object" && !Array.isArray(value);
const meaningful = (value) => typeof value === "string"
  && value.trim().length >= 3 && value.length <= 4096
  && !/^(?:unknown|tbd|todo|n\/?a|placeholder|none)$/iu.test(value.trim());
const substantiveDecision = (value) => meaningful(value)
  && value.trim().length >= 24
  && value.trim().split(" ").filter(Boolean).length >= 3;

function exactKeys(value, allowed, label, errors) {
  if (!record(value)) return false;
  for (const key of Object.keys(value)) {
    if (!allowed.includes(key)) errors.push(`${label} contains unsupported field ${key}`);
  }
  return true;
}

export function validateAndroidUXContract(contract) {
  const errors = [];
  if (!record(contract)) {
    return {
      valid: false, structurallyComplete: false, certified: false,
      readyForProduction: false, status: "BLOCKED/UNVERIFIED",
      errors: ["contract must be an object"], blockers: ["No source-bound Android contract"],
    };
  }

  exactKeys(contract, ["target", "authority", "domains"], "contract", errors);

  const target = contract.target;
  if (!record(target)) errors.push("target must be an object");
  else {
    exactKeys(target, ["platform", "screen", "module", "navigation"], "target", errors);
    if (target.platform !== "android") errors.push("target.platform must be android");
    for (const field of ["screen", "module", "navigation"]) {
      if (!meaningful(target[field])) errors.push(`target.${field} must identify the current native owner`);
    }
  }

  const authority = contract.authority;
  if (!record(authority)) errors.push("authority must bind live project sources");
  else {
    exactKeys(authority, ["typography", "fontFamily", "tokens", "localization", "backend"], "authority", errors);
    for (const field of ["typography", "fontFamily", "tokens", "localization", "backend"]) {
      if (!meaningful(authority[field])) errors.push(`authority.${field} must be source-bound and meaningful`);
    }
  }

  if (!record(contract.domains)) errors.push("domains must be an object");
  else {
    for (const field of ANDROID_UX_DOMAINS) {
      const domain = contract.domains[field];
      if (!record(domain)) {
        errors.push(`domains.${field} is missing`);
        continue;
      }
      exactKeys(domain, ["decision", "owner", "verification"], `domains.${field}`, errors);
      if (!substantiveDecision(domain.decision)) {
        errors.push(`domains.${field}.decision must explain a substantive implementation choice`);
      }
      if (!meaningful(domain.owner)) errors.push(`domains.${field}.owner must identify ownership`);
      if (!["verified", "unverified"].includes(domain.verification)) {
        errors.push(`domains.${field}.verification must be verified or unverified`);
      }
    }
    for (const field of Object.keys(contract.domains)) {
      if (!ANDROID_UX_DOMAINS.includes(field)) errors.push(`unknown Android domain: ${field}`);
    }
  }

  const callerDeclaredVerifiedDomains = ANDROID_UX_DOMAINS.filter((field) =>
    contract.domains?.[field]?.verification === "verified");
  const blockers = [
    "Structural claims cannot establish independent Android runtime, render, TalkBack, RTL, backend security or production evidence.",
    "Confirm live source and immutable evidence binding before any real target certification.",
    "The verification field is a caller declaration, not a trusted evidence result.",
  ];
  for (const field of ANDROID_UX_DOMAINS) {
    if (contract.domains?.[field]?.verification !== "verified") {
      blockers.push(`Independent verification for Android domain ${field} remains unverified`);
    }
  }

  return {
    platform: "android",
    valid: errors.length === 0,
    structurallyComplete: errors.length === 0,
    certified: false,
    readyForProduction: false,
    status: "BLOCKED/UNVERIFIED",
    domainCount: ANDROID_UX_DOMAINS.length,
    callerDeclaredVerifiedDomains,
    authorityBindingVerified: false,
    sourceEvidenceVerified: false,
    errors,
    blockers,
    scope: "Structural/native Android design review only; cannot prove build, real screen, Firebase auth, device behavior, accessibility or performance.",
  };
}
