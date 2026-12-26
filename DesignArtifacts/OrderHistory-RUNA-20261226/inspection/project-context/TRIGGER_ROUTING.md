# UX Trigger Routing — AXO, RUNA, LUM, APEX and ORION

This is the local command contract for all Pure Pets native UI/UX work. Read it whenever an incoming request contains one of the trigger patterns below.

## Trigger precedence

0. Explicit `AXO Target: <screen or component>` or `AXO <screen or component>` (case-insensitive) selects **AXIOM OMEGA 1.3.0** for this request. Load [AXO full prompt](AXO_FULL_PROMPT.md) with the actual target and all constraints. A discussion about the shortcut without a design target is not an invocation.
1. Explicit `runa <target>`, `RUNA Target: <target>` or `/runa <target>` selects **RUNA 1.0.0** for this request. Match a whole command word at the start, case-insensitively. A clear attachment or active target can supply the argument to `runa`. Quoted examples, configuration and names containing those letters do not activate RUNA.
2. Explicit `lum <target>`, `LUM Target: <target>` or `/lum <target>` selects **LUMA 1.0.0** for this request. Match a whole command word at the start, case-insensitively. A clear attachment or active target can supply the argument to `lum`. Quoted examples, configuration and names containing those letters do not activate LUMA.
3. Explicit `Apex UX`, `Apex UXDesign`, `UXDesign Apex`, or the legacy standalone `UXDesign <target>` selects **APEX** for that request.
4. Explicit `Orion UX` or `Orion UXDesign` selects **ORION** for that request.
5. The trigger matching is case-insensitive. Variations such as `Apex UX Setting Screen`, `Apex UXDesign this screen`, `Orion UX this screen` and `Orion UX Settings Screen` are valid.
6. If AXO, RUNA, LUM, APEX or ORION are explicitly requested together and the intended driver is unclear, ask one concise clarification. Keep the selected driver independent.
7. The target is whatever screen/component/feature/flow/file(s)/screenshot(s) the user supplies. Pass all targets and explicit constraints verbatim into the chosen skill request. If the user supplies no usable target, ask one concise question.
8. An explicit AXO, RUNA, LUM or APEX trigger overrides the workspace's default ORION native UI routing only for that invocation. It does not change ORION's default status for unqualified native UI work.

## Response contract

- AXO target execution: the first visible assistant response starts exactly with `OK SAM AXO STARTING`.
- For a RUNA target, start the first visible response exactly with `OK SAM RUNA STARTING`.
- For a LUM target, start the first visible response exactly with `OK SAM LUM STARTING`.
- APEX target execution: the first visible assistant response starts exactly with `APEX ABSOLUTE UX STARTING …`.
- ORION target execution: the first visible assistant response starts exactly with `ORION ABSOLUTE UX STARTING …`.
- Emit the required opening before tool calls, progress messages or other prose.
- A discussion about AXO, RUNA, LUM, APEX or ORION without an execution target is not an activation and does not require the execution opening.

## Full prompt invocation (mandatory)

- `AXO Target: <target(s)>` (or `AXO <target(s)>`) → load [AXO full prompt](AXO_FULL_PROMPT.md), bind the current target(s) and constraints, and execute through the installed AXIOM OMEGA 1.3.0 plugin.
- `runa <target>`, `RUNA Target: <target>` or `/runa <target>` → load the [RUNA full prompt](RUNA_FULL_PROMPT.md) once with the given targets, attachments, constraints and stopping point. Use RUNA 1.0.0.
- `lum <target>`, `LUM Target: <target>` or `/lum <target>` → load the [LUM full prompt](LUM_FULL_PROMPT.md) once with the given targets, attachments, constraints and stopping point. Use LUMA 1.0.0.
- `Apex UX <target(s)>` → load [APEX OMEGA full prompt](APEX_OMEGA_FULL_PROMPT.md), bind the current target(s) and constraints, and execute through the APEX plugin.
- `Orion UX <target(s)>` → load [ORION OMEGA full prompt](ORION_OMEGA_FULL_PROMPT.md), bind the current target(s) and constraints, and execute through the ORION plugin.
- The full prompt is the user's design mandate; the local wrapper and installed plugin define its execution and evidence contracts. Load the whole prompt on each explicit invocation; a short summary is not a substitute.
- Replace the two execution placeholders in the working request, not in the saved master file. Retain all attachments, target names, contextual references and constraints. No additional long prompt paste is required.
- Emit the exact selected opening above before tools or progress. Mentioning a trigger while explaining or configuring the commands is not itself a design invocation.

## Local skill entrypoints

- AXO: read and invoke `.codex/plugins/axiom/skills/axiom/SKILL.md` (`$axiom`); use its current 1.3.0 references and evidence contract.
- For RUNA, use `.codex/plugins/runa/skills/runa/SKILL.md` (`$runa`) with its morphological paradigm synthesis, optical rhythm, fluid kinematics and evidence rules.
- For LUM, use `.codex/plugins/luma/skills/luma/SKILL.md` (`$luma`) with its scope and evidence rules.
- APEX: read and invoke `.codex/plugins/apex/skills/apex/SKILL.md` (`$apex`); follow `.codex/plugins/apex/references/absolute-omega.md` and the task-relevant APEX specialist contracts.
- ORION: read and invoke `.codex/plugins/orion/skills/orion/SKILL.md` (`$orion`); follow `.codex/plugins/orion/references/absolute-omega.md` and the task-relevant ORION specialist contracts.

## Execution requirements

All protocols inherit the user's full creative, cognitive UX, visual, native engineering, accessibility, localization, motion, performance, state-coverage, adversarial review and recursive refinement mandate. The local protocol documents in this directory are the concise operational wrappers; the installed skill packages remain the executable capability authority.

- Inspect the actual repository and target source before implementation. Follow root and repository-local `AGENTS.md`, governance, feature ownership and security maps.
- Use explicit OMEGA for material redesign/invention as required by the selected skill. Narrow repair, exact parity, audit and animation work must retain their declared scope.
- Explore structurally different directions when the task warrants it; do not perform cosmetic variation theatre.
- Select one coherent, product-specific solution and implement it in real production source when authorized.
- Preserve existing platform architecture, behavior, data, navigation, backend/API contracts, permissions, analytics, design tokens and user data.
- Include hierarchy, spacing, typography, semantic color, geometry, motion, interaction states, loading/empty/error/success, accessibility, RTL/LTR, performance and reusable-cell stability as applicable.
- Inspect actual rendered output when a valid capture path exists. A source inspection is not visual proof; a still image is not motion/runtime proof.
- Validate with the actual available tests/build/device/runtime tools within repository policy. Report each evidence level accurately.
- Do not modify unrelated files, overwrite concurrent work, deploy, release, mutate production data, change security rules or perform irreversible actions without explicit current authorization.
- Do not fabricate tool activation, independent reviews, user testing, renders, performance measurements, scores or certification.
- Finish with changed files, design/engineering decisions, preserved behavior, actual verification, warnings, blockers and unverified items.

## Required reading

- AXO: [Full prompt](AXO_FULL_PROMPT.md) and `.codex/plugins/axiom/skills/axiom/SKILL.md`.
- RUNA uses the [RUNA full prompt](RUNA_FULL_PROMPT.md) and `.codex/plugins/runa/skills/runa/SKILL.md`.
- LUM uses the [full prompt](LUM_FULL_PROMPT.md) and `.codex/plugins/luma/skills/luma/SKILL.md`.
- APEX: [Full prompt](APEX_OMEGA_FULL_PROMPT.md) and [APEX Absolute UX](APEX_ABSOLUTE_UX.md)
- ORION: [Full prompt](ORION_OMEGA_FULL_PROMPT.md) and [ORION Absolute UX](ORION_ABSOLUTE_UX.md)
