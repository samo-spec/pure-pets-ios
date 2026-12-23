# Accessibility contract

Treat accessibility as user-visible behavior. Verify source semantics and run assistive-technology checks when the target and authorization allow them.

## Prefer semantic controls

- Prefer native `Button`, `Toggle`, `Menu`, text input, selection, navigation, and adjustable controls.
- Expose custom controls with correct names, values, traits, actions, and adjustable behavior.
- Preserve an equivalent visible and accessible path for every essential action.
- Hide decorative content from the accessibility tree.
- Combine children only when one utterance and one action represent the entire group.

## Verify runtime behavior

Check every applicable target configuration:

| Area | Verify |
|---|---|
| VoiceOver | Labels, values, hints, traits, grouping, custom actions, reading order, announcements, and focus restoration |
| Voice Control | Unique contextual names and discoverable actions |
| Switch Control | Reachability, grouping, scan order, and activation |
| Full Keyboard Access | Focus visibility, traversal order, activation, escape, and shortcuts |
| Pointer | Hover and pointer affordances without pointer-only behavior |
| Dynamic Type | Supported minimum through AX5, wrapping, reflow, scrolling, and unblocked actions |
| Contrast | Light, dark, increased contrast, and project-defined measured ratios |
| Differentiate Without Color | Text, shape, icon, or pattern alternatives for semantic color |
| Reduce Transparency | Legibility and hierarchy when translucent effects change |
| Reduce Motion | Equivalent meaning and preserved task completion |
| Bold Text and Button Shapes | Layout resilience and recognizable actions |
| Errors | Field association, announcement, focus placement, and recovery |

Use the platform's minimum target guidance and the target's own requirements. Avoid presenting a single lexical scan or screenshot as assistive-technology proof.

## Design for large content

- Let primary content wrap or reflow.
- Preserve control reachability and meaningful grouping at large sizes.
- Replace rigid horizontal arrangements with adaptive stacks when evidence requires it.
- Test long localized strings, missing media, validation errors, keyboard presentation, and orientation changes at AX5.
- Keep tap targets compliant with current platform guidance; verify custom hit regions rather than inferring them from visuals.

## Record evidence

Record device or simulator type, OS, content-size category, accessibility settings, language, target state, action sequence, result, artifact, timestamp, and reviewer identity. Mark unavailable runtime checks `UNVERIFIED`.
