# Component and token inventory

Inventory the target before proposing components. Do not carry component names, colors, fonts, spacing, radii, or timing from another product.

## Record target primitives

| Family | Existing primitive | Owner | Variants | Reachable states | Accessibility | RTL/adaptation | Evidence |
|---|---|---|---|---|---|---|---|
| Actions |  |  |  |  |  |  |  |
| Inputs |  |  |  |  |  |  |  |
| Navigation |  |  |  |  |  |  |  |
| Surfaces |  |  |  |  |  |  |  |
| Feedback |  |  |  |  |  |  |  |
| Data display |  |  |  |  |  |  |  |
| Media |  |  |  |  |  |  |  |
| Domain-specific |  |  |  |  |  |  |  |

Record only verified repository types. Mark missing primitives as gaps instead of inventing names.

## Inventory semantic tokens

Record existing semantic roles for:

- foreground and background colors;
- action, selection, focus, status, and destructive colors;
- typography roles and scaling behavior;
- spacing and layout rhythm;
- shape and corner roles;
- elevation and material roles;
- iconography;
- motion timing and curves.

Prefer semantic roles over raw values. Extend the system only when multiple target surfaces share a proven semantic need.

## Model reachable states

For each primitive, record only states its semantics can reach:

- idle, pressed, focused, hovered, selected, disabled;
- validating, processing, success, failure;
- loading, loaded, empty, partial, stale, offline, missing media;
- presented, dismissing, interrupted;
- compact, regular, large text, RTL, increased contrast, Reduce Motion.

Avoid adding fictional hover, loading, error, skeleton, or empty states to components that cannot enter them.

## Compose screens

Compose existing primitives when their semantics fit. Keep feature styling local when no reusable concern exists. Avoid creating a universal component that erases domain behavior or forces unrelated screens into one shape.
