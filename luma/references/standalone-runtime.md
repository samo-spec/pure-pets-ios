# Standalone LUMA runtime contract

`luma` imports only Node built-ins and files inside this package. It has no runtime dependency on a prior plugin, a cache, a marketplace, a browser, a renderer, a device, or external design/image integrations.

The MCP server is `luma-tools` with 40 read-only tools, including source/creative bundle resolution, native UX/motion contract validation, eight computational experience invention analyzers, and two native Android Compose and UX validation tools. Production evidence verification requires `SWIFTYMAX_NEXTGEN_V10_HOST_TRUST_CONFIG` (or legacy `LUMA_HOST_TRUST_CONFIG`), an absolute current-user-owned non-symlink JSON file outside the evidence root. The bundle cannot select its own trust policy or expected target. Creative-bundle verification additionally requires the protected host configuration to provide exact `expectedCreativeScope: { "mode": <supported mode>, "materialChange": <boolean> }`; missing or mismatched scope fails closed.

iOS/iPadOS proof requires a connected physical device; simulators and browser previews are rejected for native runtime proof. When a trusted host exposes `SWIFTYMAX_NEXTGEN_V10_REMAINING_USAGE_PERCENT` at 20 or below, new tests remain `BLOCKED/UNVERIFIED`. The plugin never estimates missing usage or capabilities.
