# Native UX domain playbook

Use this playbook while populating the exact `8.0` contract defined by `src/core/native-ux-contract.mjs`. Re-read the executable source before producing a machine-consumed object.

## 1. Task, frequency, context, and risk

Required claims:

- `primaryTaskAndOutcome`: name what the person is trying to complete and the observable completion state.
- `frequencyUrgencyAndContext`: record estimated recurrence, time pressure, one-handed or interrupted use, and relevant device context.
- `errorConsequenceAndRecoveryPriority`: state the cost of delay, duplication, wrong selection, data loss, or irreversible action.

Required safety decisions:

- `dominantOutcomeIsUnambiguous`
- `frequencyShapesInteractionCost`
- `errorCostHasRecovery`

Remove steps and motion as frequency rises. Do not optimize a rare onboarding moment like a frequently repeated operational action.

## 2. Navigation, presentation, dismissal, and restoration

Required claims:

- `entryRouteAndNavigationOwner`
- `presentationIdentityAndOwner`
- `backDismissalAndUnsavedData`
- `deepLinkAndRestorationContinuity`

Required safety decisions:

- `singleNavigationOwner`
- `singlePresentationOwner`
- `systemBackAndDismissalPreserved`
- `unsavedDataProtected`
- `restorationPathDefined`

Trace stack, modal, sheet, full-screen, tab, split-view, deep-link, and UIKit/SwiftUI bridge ownership. Define interactive dismissal and unsaved changes explicitly. Restoration must preserve semantic state rather than a transient view index.

## 3. State ownership and asynchronous work

Required claims:

- `stateOwnerAndLifetime`
- `asyncOwnerAndCancellation`
- `listenerOwnershipAndStaleResults`
- `repeatedInputAndIdempotency`

Required safety decisions:

- `singleStateOwner`
- `singleAsyncOwner`
- `cancellationAndLifecycleStopDefined`
- `staleResultsRejected`
- `repeatedInputIsSafe`

Identify who creates, retains, mutates, and releases state, tasks, delegates, observations, and listeners. Bind results to the request or selection that originated them. Prevent duplicate writes and conflicting loading states.

## 4. Focus, keyboard, and input modalities

Required claims:

- `focusOwnerAndInitialFocus`
- `keyboardAvoidanceSubmitAndDismissal`
- `errorAndPresentationFocusRestoration`
- `touchKeyboardVoiceAndSwitchPaths`

Required safety decisions:

- `focusOrderDefined`
- `keyboardDoesNotObscureActions`
- `errorFocusAndReturnFocusDefined`
- `alternateInputPathAvailable`

Test first focus, field progression, submit, cancel, validation errors, sheet presentation and dismissal, hardware keyboard, Voice Control, and Switch Control. Never steal focus repeatedly during async updates.

## 5. Scrolling, selection, and position continuity

Required claims:

- `stableIdentityAndSelectionOwner`
- `scrollPositionOwnership`
- `refreshLanguageAndRestorationContinuity`

Required safety decisions:

- `stableDomainIdentity`
- `scrollContinuityDefined`
- `selectionRestorable`

This is the only domain that may be `not-applicable`. Absence must be proven by current source and reachability evidence. Otherwise define item identity, selection ownership, insertion/deletion behavior, refresh anchoring, language-change continuity, and restored position.

## 6. Touch ergonomics, system gestures, and safe areas

Required claims:

- `platformTargetsAndHitRegions`
- `systemGestureCoexistence`
- `safeAreasBarsAndSystemChrome`
- `customGestureAlternatives`

Required safety decisions:

- `platformTargetAndHitRegionPass`
- `gestureAlternativeAvailable`
- `systemEdgeGesturesPreserved`
- `interactiveContentRespectsSafeAreas`

Measure the platform’s current target guidance; do not infer reachability from icon size alone. Cover navigation edges, home indicator, status and navigation bars, tab bars, keyboard, Dynamic Island, split view, pointer, and competing gesture recognizers.

## 7. Adaptive reflow and Dynamic Type through AX5

Required claims:

- `compactRegularAndMultitaskingReflow`
- `dynamicTypeThroughAX5`
- `longContentKeyboardAndOrientation`
- `hierarchyAndActionPriorityPreservation`

Required safety decisions:

- `reflowsWithoutClippingOrOverlap`
- `ax5ActionsRemainReachable`
- `longContentRemainsOperable`
- `orientationAndMultitaskingCovered`

Treat AX5 as a reflow mode, not a font stress test. Actions must remain reachable without truncating meaning. Cover long Arabic and English copy, multi-line controls, keyboard presence, rotation, iPad multitasking, compact height, and content that grows asynchronously.

## 8. Accessibility semantics, focus, and alternate input

Required claims:

- `namesValuesTraitsAndActions`
- `readingOrderAndGrouping`
- `focusAnnouncementsErrorsAndRecovery`
- `voiceControlSwitchControlKeyboardAndNonColor`

Required safety decisions:

- `semanticControlsOrCompleteCustomSemantics`
- `readingOrderIsIntentional`
- `accessibilityFocusRestorationDefined`
- `meaningDoesNotDependOnColor`
- `alternateInputsRemainReachable`

Prefer native controls whose semantics match. For custom controls, define label, value, traits, actions, grouping, adjustable behavior, activation target, and focus order. Announce material state changes without chatter and move focus only when it improves recovery.

## 9. RTL, mixed-script content, and locale behavior

Required claims:

- `logicalLayoutAndReadingOrder`
- `mixedScriptIsolationAndLocaleFormatting`
- `directionalSymbolsGesturesAndMotion`
- `liveLanguageChangeAndStateContinuity`

Required safety decisions:

- `logicalDirectionsUsed`
- `mixedScriptContentProtected`
- `directionalAssetsAndTransitionsReviewed`
- `rtlAndLtrTaskParity`

Use leading/trailing and semantic direction. Do not mirror nondirectional imagery, media playback, clocks, or universally understood symbols blindly. Isolate bidirectional identifiers and format dates, numbers, currency, names, addresses, and units by locale. Language changes must not reset work or corrupt navigation and selection.

## 10. Feedback, permissions, destructive actions, and recovery

Required claims:

- `processingSuccessAndFailureFeedback`
- `permissionAndPrivacyContext`
- `destructiveConfirmationUndoAndDataLoss`
- `offlineErrorAndRetryRecovery`

Required safety decisions:

- `processingPreventsDuplicateActions`
- `permissionsAreContextualAndHonest`
- `destructiveRecoveryIsDefined`
- `errorsHaveReachableRecovery`

Keep progress truthful, prevent duplicate actions, preserve retained content, and expose actionable errors. Ask for permissions at the feature boundary, explain the real benefit, handle restricted/denied states, and never imply that Settings guarantees success. Pair destructive consequences with confirmation, undo, or another proportionate recovery path.

## 11. Native components, source-bound tokens, dark mode, and contrast

Required claims:

- `nativeComponentChoicesAndExceptions`
- `designTokenOwnership`
- `darkModeAndIncreasedContrast`
- `materialsReduceTransparencyAndAppearanceFallbacks`

Required safety decisions:

- `nativePrimitivesPreferredWhenSemanticsFit`
- `tokensAreSourceBound`
- `darkModeIsCovered`
- `increasedContrastIsCovered`
- `reduceTransparencyFallbackIsCovered`

Select native primitives by semantic fit, not appearance alone. Document why any custom component is necessary. Resolve color, type, spacing, material, and radius decisions to current product sources. Prove dark appearance, increased contrast, Reduce Transparency, and legible fallbacks without assuming translucency.
