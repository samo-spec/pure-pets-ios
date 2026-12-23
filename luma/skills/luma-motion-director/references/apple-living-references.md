# External living Apple references

These links point to official Apple documentation and sessions. They are external and living: Apple can revise guidance, APIs, availability, and URLs independently of this package. Recheck them for the current deployment target. They inform implementation; `src/core/motion-contract.mjs` remains the executable V8 policy authority.

- [Human Interface Guidelines: Motion](https://developer.apple.com/design/human-interface-guidelines/motion)
- [Human Interface Guidelines: Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility)
- [Human Interface Guidelines: Layout](https://developer.apple.com/design/human-interface-guidelines/layout)
- [Human Interface Guidelines: Right to left](https://developer.apple.com/design/human-interface-guidelines/right-to-left)
- [SwiftUI `accessibilityReduceMotion`](https://developer.apple.com/documentation/swiftui/environmentvalues/accessibilityreducemotion)
- [WWDC23: Explore SwiftUI animation](https://developer.apple.com/videos/play/wwdc2023/10156/)

Use the HIG to refresh motion purpose, comfort, accessibility, layout, safe-area, and RTL considerations. Use the SwiftUI environment value to respond to the current preference, including changes during the view lifetime. Use the WWDC session to reason about SwiftUI updates, interpolation, animation, and transactions—not as permission to add motion without a product decision.
