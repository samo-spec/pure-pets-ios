# Pure Pets brand source rule

The plugin does not carry or recreate a Pure Pets logo. At execution time, locate the current PP token authority and approved assets in the target source. In the known iOS family this is commonly exposed through `PPDesignTokens`, `PurePets-DesignSystem`, and `PPPaletteHex`; verify the current source rather than copying an old palette snapshot.

Bind interface decisions to semantic roles: `ppPrimary`, `ppPressedAction`, `ppPremiumAccent`, `ppBackground`, `ppSurface`, `ppTextPrimary`, and `ppTextSecondary`. Arabic is primary and English is secondary. Do not hardcode a logo, synthesize a mark, trace a screenshot, or use a lookalike when the approved source cannot be found.
