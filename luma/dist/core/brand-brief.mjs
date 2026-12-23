const PURE_PETS_REQUIRED_ROLES = Object.freeze({
  primaryAction: "ppPrimary",
  pressedAction: "ppPressedAction",
  premiumAccent: "ppPremiumAccent",
  background: "ppBackground",
  surface: "ppSurface",
  primaryText: "ppTextPrimary",
  secondaryText: "ppTextSecondary",
});

function isRecord(value) {
  return Boolean(value) && typeof value === "object" && !Array.isArray(value);
}

function hasText(value, maximum = 4096) {
  return typeof value === "string" && value.trim().length > 0 && value.length <= maximum;
}

const normalize = s => String(s).normalize("NFKC").toLowerCase().replace(/\u0640|[\u064B-\u065F]/gu, "").replace(/[^\p{L}\p{N}]/gu, "");
const beiruti = /^beiruti(?:[- ]?(?:thin|extra ?light|light|regular|medium|semi ?bold|bold|extra ?bold|black|variablefont[_-]wght))?$/iu;

export function declaredBrandFonts(record) {
  const names = [];
  const visit = (item, depth) => {
    if (depth > 5 || !item || typeof item !== "object") return;
    for (const [key, value] of Object.entries(item)) {
      if (["fontFamily","fontName","typeface","brandFont","fontFamilies","fonts"].includes(key)
        || (key === "font" && typeof value === "string")) {
        if (Array.isArray(value)) names.push(...value.slice(0,128));
        else if (isRecord(value)) names.push(...Object.values(value).slice(0,128));
        else names.push(value);
      } else if (key === "family" && depth > 0) names.push(value);
      else if (["typography","font","styles","textStyles","typeScale"].includes(key) || depth > 0) visit(value, depth + 1);
    }
  };
  visit(record, 0);
  return names;
}

export function validBrandFont(name) {
  return typeof name === "string" && beiruti.test(name.trim());
}

function sourceEvidenceIds(value, errors) {
  if (!Array.isArray(value) || value.length === 0) {
    errors.push("brandBrief.evidence must contain named source evidence");
    return new Set();
  }
  const ids = new Set();
  value.forEach((entry, index) => {
    const label = `brandBrief.evidence[${index}]`;
    if (!isRecord(entry)) {
      errors.push(`${label} must be an object`);
      return;
    }
    for (const field of ["id", "locator", "observation"]) {
      if (!hasText(entry[field])) errors.push(`${label}.${field} is required`);
    }
    if (hasText(entry.id)) {
      if (ids.has(entry.id)) errors.push(`${label}.id must be unique`);
      ids.add(entry.id);
    }
  });
  return ids;
}

/**
 * Validates brand ownership without inventing a palette or redrawing a logo.
 * The Pure Pets branch binds only to semantic tokens from the product authority.
 * Separates structural document validity from independent authority resolution.
 * @param {object} brandBrief
 * @param {{ sourceResolver?: Function, hostContext?: object, brandAuthorityResolved?: boolean, tokenValuesVerified?: boolean, approvedLogoVerified?: boolean, typographyVerified?: boolean }} [options]
 */
export function validateBrandBrief(brandBrief, options = {}) {
  const errors = [];
  if (!isRecord(brandBrief)) {
    return {
      valid: false,
      evaluationStatus: "REJECTED",
      evidenceLevel: "DECLARED",
      brandBriefStructureValid: false,
      brandAuthorityResolved: false,
      tokenValuesVerified: false,
      approvedLogoVerified: false,
      brandReadyForImplementation: false,
      purePetsReady: false,
      targetCertified: false,
      errors: ["brandBrief must be an object"],
    };
  }
  if (!hasText(brandBrief.brandName)) errors.push("brandBrief.brandName is required");
  if (!["generic", "pure-pets"].includes(brandBrief.brandSystem)) {
    errors.push("brandBrief.brandSystem must be generic or pure-pets");
  }
  if (!hasText(brandBrief.tokenAuthority)) errors.push("brandBrief.tokenAuthority is required");
  if (!hasText(brandBrief.logoAuthority)) errors.push("brandBrief.logoAuthority is required");
  const evidenceIds = sourceEvidenceIds(brandBrief.evidence, errors);

  if (!Array.isArray(brandBrief.localeOrder) || brandBrief.localeOrder.length === 0
    || brandBrief.localeOrder.some((locale) => !hasText(locale, 32))) {
    errors.push("brandBrief.localeOrder must contain one or more BCP-47 locale identifiers");
  }

  const roleMap = new Map();
  if (!Array.isArray(brandBrief.colorRoles) || brandBrief.colorRoles.length < 4) {
    errors.push("brandBrief.colorRoles must contain at least four semantic color roles");
  } else {
    brandBrief.colorRoles.forEach((entry, index) => {
      const label = `brandBrief.colorRoles[${index}]`;
      if (!isRecord(entry)) {
        errors.push(`${label} must be an object`);
        return;
      }
      if (!hasText(entry.role, 128) || !hasText(entry.token, 256)) {
        errors.push(`${label}.role and ${label}.token are required`);
      }
      if (!hasText(entry.sourceEvidenceId, 256) || !evidenceIds.has(entry.sourceEvidenceId)) {
        errors.push(`${label}.sourceEvidenceId must reference brand evidence`);
      }
      if (roleMap.has(entry.role)) errors.push(`${label}.role must be unique`);
      roleMap.set(entry.role, entry.token);
    });
  }

  const logoUse = brandBrief.logoUse;
  if (!isRecord(logoUse)) {
    errors.push("brandBrief.logoUse must be an object");
  } else {
    for (const field of ["assetSource", "placementPurpose", "clearSpace", "sourceEvidenceId"]) {
      if (!hasText(logoUse[field])) errors.push(`brandBrief.logoUse.${field} is required`);
    }
    if (logoUse.reconstructionForbidden !== true) {
      errors.push("brandBrief.logoUse.reconstructionForbidden must be true");
    }
    if (!Array.isArray(logoUse.prohibited) || logoUse.prohibited.length < 3
        || logoUse.prohibited.some(rule => !hasText(rule, 256) || !normalize(rule))
        || new Set(logoUse.prohibited.map(normalize)).size !== logoUse.prohibited.length) {
      errors.push("brandBrief.logoUse.prohibited must name at least three distinct prohibited treatments");
    }
    if (!evidenceIds.has(logoUse.sourceEvidenceId)) {
      errors.push("brandBrief.logoUse.sourceEvidenceId must reference brand evidence");
    }
  }

  const purePets = brandBrief.brandSystem === "pure-pets";
  const fonts = declaredBrandFonts(brandBrief);
  if (purePets) {
    if (!["purepets","بيوربيتس","بيوربتس"].includes(normalize(brandBrief.brandName))) {
      errors.push("Conflicting brand identity for Pure Pets");
    }
    if (!fonts.every(validBrandFont)) errors.push("Pure Pets typography must use the approved Beiruti family");
    if (brandBrief.typography?.sourceEvidenceId !== undefined && !evidenceIds.has(brandBrief.typography.sourceEvidenceId))
      errors.push("Typography must reference brand evidence");
    if (brandBrief.localeOrder?.[0] !== "ar" || !brandBrief.localeOrder?.includes("en")) {
      errors.push("Pure Pets branding requires Arabic-first localeOrder with English included");
    }
    for (const [role, token] of Object.entries(PURE_PETS_REQUIRED_ROLES)) {
      if (roleMap.get(role) !== token) {
        errors.push(`Pure Pets ${role} must bind to verified semantic token ${token}`);
      }
    }
    const sourceText = `${brandBrief.tokenAuthority}\n${brandBrief.logoAuthority}\n${(Array.isArray(brandBrief.evidence) ? brandBrief.evidence : []).map((entry) => entry?.locator).join("\n")}`;
    if (!/(PPDesignTokens|PurePets-DesignSystem|PPPaletteHex)/u.test(sourceText)) {
      errors.push("Pure Pets brand evidence must locate PPDesignTokens, PurePets-DesignSystem, or PPPaletteHex");
    }
  }

  const structureValid = errors.length === 0;
  // Unless options explicitly provide authenticated source authority verification, authority is unverified
  const brandAuthorityResolved = Boolean(options.brandAuthorityResolved === true);
  const tokenValuesVerified = Boolean(options.tokenValuesVerified === true);
  const approvedLogoVerified = Boolean(options.approvedLogoVerified === true);
  const typographyVerified = !purePets || (fonts.length > 0 && evidenceIds.has(brandBrief.typography?.sourceEvidenceId)
    && options.typographyVerified === true && fonts.every(validBrandFont));
  const brandReadyForImplementation = structureValid && typographyVerified && brandAuthorityResolved && tokenValuesVerified && approvedLogoVerified;

  return {
    valid: structureValid,
    evaluationStatus: brandReadyForImplementation ? "SOURCE_APPROVED" : structureValid ? "STRUCTURE_VALID_AUTHORITY_UNVERIFIED" : "REJECTED",
    evidenceLevel: brandAuthorityResolved ? "SOURCE_RESOLVED" : "DECLARED",
    brandBriefStructureValid: structureValid,
    brandAuthorityResolved,
    tokenValuesVerified,
    approvedLogoVerified,
    brandReadyForImplementation,
    typographyVerified,
    purePetsReady: purePets && brandReadyForImplementation,
    brandSystem: brandBrief.brandSystem,
    semanticRoles: [...roleMap.entries()].map(([role, token]) => ({ role, token })),
    targetCertified: false,
    errors,
  };
}
