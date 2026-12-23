export function purePetsBrief() {
  return {
    brandName: "Pure Pets",
    brandSystem: "pure-pets",
    tokenAuthority: "PurePets-DesignSystem.swift / PPDesignTokens / PPPaletteHex",
    logoAuthority: "Approved Pure Pets asset catalog",
    evidence: [{ id: "pp-source", locator: "PPDesignTokens.swift", observation: "Current semantic PP token authority." }],
    localeOrder: ["ar", "en"],
    colorRoles: [
      { role: "primaryAction", token: "ppPrimary", sourceEvidenceId: "pp-source" },
      { role: "pressedAction", token: "ppPressedAction", sourceEvidenceId: "pp-source" },
      { role: "premiumAccent", token: "ppPremiumAccent", sourceEvidenceId: "pp-source" },
      { role: "background", token: "ppBackground", sourceEvidenceId: "pp-source" },
      { role: "surface", token: "ppSurface", sourceEvidenceId: "pp-source" },
      { role: "primaryText", token: "ppTextPrimary", sourceEvidenceId: "pp-source" },
      { role: "secondaryText", token: "ppTextSecondary", sourceEvidenceId: "pp-source" },
    ],
    logoUse: {
      assetSource: "Approved asset catalog reference",
      placementPurpose: "Existing navigation identity",
      clearSpace: "Use the approved asset clear-space rule",
      sourceEvidenceId: "pp-source",
      reconstructionForbidden: true,
      prohibited: ["tracing", "redrawing", "lookalike marks"],
    },
  };
}
