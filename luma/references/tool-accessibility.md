# Tool accessibility contract

The package has one deterministic local MCP server and no bundled external renderer or design-service dependency. It must never claim a capability merely because the request calls for it.

| Capability | Plugin expectation | Truthful fallback |
|---|---|---|
| Local MCP | `swiftymax-nextgen-category-tools-v8` starts with Node and exposes 30 read-only tools | Block package/tool validation if local stdio smoke fails |
| Browser renderer/capture/DOM | Host-provided Browser is preferred for web validation | Mark web visual review blocked when no actual renderer, screenshot, DOM, responsive viewport, or image-inspection path exists |
| Physical Apple device | Host-provided connected physical device only for native runtime/accessibility/motion/performance proof | Browser/fixture evidence remains supplementary; never substitute a simulator or web preview |
| Image inspection | Actual screenshot bytes plus pixel inspection are required | Do not accept text-only artifact IDs or a file extension as visual proof |
| External design/image services | Figma, Open Design, OpenArt, CreativeClaw, Context7, and similar services are optional only when exposed and authorized | Do not add them as hidden prerequisites or silently route private data to them |
| Pure Pets tokens/assets | Read from the target’s verified design-system and approved asset source | Mark logo/token use unavailable; never recreate or guess the mark/palette |

`plan_visual_validation` records the real host capability matrix. `verify_visual_review_bundle` validates what was actually captured. Neither tool certifies a product target on its own.
