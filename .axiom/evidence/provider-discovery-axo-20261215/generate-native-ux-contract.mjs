import fs from "node:fs";
import { pathToFileURL } from "node:url";
const dir = "/Users/mohammedahmed/Desktop/PurePets/PurePetsProjects/Pure Pets Users IOS/.axiom/evidence/provider-discovery-axo-20261215";
const plugin = "/Users/mohammedahmed/Desktop/PurePets/PurePetsProjects/.codex/plugins/axiom/dist/core/native-ux-contract.mjs";
const { NATIVE_UX_DOMAIN_CONTRACTS } = await import(pathToFileURL(plugin).href);
const snapshot = JSON.parse(fs.readFileSync(dir + "/source-snapshot.json", "utf8"));
const src = Object.fromEntries(snapshot.sources.map((s) => [s.id, s]));
const evidence = [
  ["provider-screen-source","Pure Pets/MainApp/Accessories/AccessFiles/PPProviderCompaniesSwiftUI.swift","1-1176","Provider store, screen, rails, results grid, provider card and navigation wrapper."],
  ["provider-data-bridge-header","Pure Pets/MainApp/Accessories/AccessFiles/PPProviderStorefrontDataBridge.h","9-55","Provider record and public data-bridge API contract."],
  ["provider-data-bridge-implementation","Pure Pets/MainApp/Accessories/AccessFiles/PPProviderStorefrontDataBridge.m","117-300","Provider fetch, grouping, profile hydration and rating summary implementation."],
  ["provider-home-route","Pure Pets/MainApp/ModrenAppVC/PPHomeViewController.m","454-469","Home category entry route pushes ProviderCompaniesListVC."],
  ["provider-design-tokens","Pure Pets/DesignFiles/PP/PPStyles/PPDesignTokens.h","16-105","Source-owned spacing, corner and motion tokens."],
  ["provider-design-system","Pure Pets/DesignFiles/PP/PPStyles/PurePets-DesignSystem.swift","15-263","SwiftUI semantic color, spacing and corner tokens."],
  ["provider-ar-localization","Pure Pets/ar.lproj/Localizable.strings","3682-3735","Arabic provider discovery and marketplace localization."],
  ["provider-en-localization","Pure Pets/en.lproj/Localizable.strings","3706-3735","English provider discovery and marketplace localization."]
].map(([id,path,locator,observation]) => ({
  id, path, sha256:src[id].sha256, bytes:src[id].bytes, locator, observation
}));
const observed = (value, ids) => ({status:"observed",value,evidenceIds:ids,reasoning:null});
const inferred = (value, reasoning, ids) => ({status:"inferred",value,evidenceIds:ids,reasoning});
const unknown = (reasoning, ids) => ({status:"unknown",value:null,evidenceIds:ids,reasoning});
const pass = (observation, ids) => ({status:"pass",evidenceIds:ids,observation});
const unverified = (observation, ids) => ({status:"unverified",evidenceIds:ids,observation});
const D = {};
const add = (domain, claims, safetyChecks, ids) => {
  D[domain] = {
    applicability:"applicable",
    claims,
    safetyChecks,
    verification:{
      status:"unverified",
      method:"source-audit",
      evidenceIds:ids,
      observation:"This is a source-grounded contract only; native target execution, accessibility and visual proof have not been collected."
    },
    notApplicable:null
  };
};
const s="provider-screen-source", b="provider-data-bridge-header", bi="provider-data-bridge-implementation", r="provider-home-route", t="provider-design-tokens", ds="provider-design-system", ar="provider-ar-localization", en="provider-en-localization";
add("taskFrequencyRisk",{
  primaryTaskAndOutcome:observed("The primary task is to discover a provider relevant to a pet category and open that provider's storefront.",[s,r]),
  frequencyUrgencyAndContext:unknown("No analytics or user research was inspected, so actual task frequency and urgency remain unknown.",[s]),
  errorConsequenceAndRecoveryPriority:inferred("A wrong local filter is recoverable by clearing search/category or resetting no-results; a failed directory fetch needs a distinct retry path.","The store exposes clear/reset and retry actions and separate failed/no-results states.",[s])
},{
  dominantOutcomeIsUnambiguous:unverified("The source shows the task path, but the redesigned hierarchy has not been rendered or tested.",[s]),
  frequencyShapesInteractionCost:unverified("Interaction frequency has not been measured with analytics or users.",[s]),
  errorCostHasRecovery:pass("The source provides clear-search, category toggle-to-clear, no-results reset and failed-fetch retry actions.",[s])
},[s,r]);
add("navigationPresentationDismissalRestoration",{
  entryRouteAndNavigationOwner:observed("PPHomeViewController pushes ProviderCompaniesListVC with category identifier, title key and subtitle key.",[r]),
  presentationIdentityAndOwner:observed("ProviderCompaniesViewController hosts the SwiftUI screen and owns UIKit push/pop/dismiss behavior.",[s,r]),
  backDismissalAndUnsavedData:observed("The back action clears search focus and delegates to the controller's existing pop/dismiss closure; the screen has no transactional unsaved form.",[s]),
  deepLinkAndRestorationContinuity:unknown("No provider-discovery deep-link or process-restoration path was inspected.",[s,r])
},{
  singleNavigationOwner:pass("UIKit ProviderCompaniesViewController remains the single navigation owner; SwiftUI delegates through closures.",[s,r]),
  singlePresentationOwner:pass("The existing hosting controller owns the provider discovery presentation.",[s]),
  systemBackAndDismissalPreserved:unverified("Interactive pop and dismissal need a physical-device gesture test after visual changes.",[s,r]),
  unsavedDataProtected:pass("The screen has search/filter state but no transactional unsaved form.",[s]),
  restorationPathDefined:unverified("Process restoration and deep-link restoration were not runtime-tested.",[s,r])
},[s,r]);
add("ownershipAsync",{
  stateOwnerAndLifetime:observed("PPProviderCompaniesStore owns records, search, discovery mode, pet category, compact layout, favorites and phase.",[s]),
  asyncOwnerAndCancellation:observed("The store owns the load token and receives asynchronous results from PPProviderStorefrontDataBridge; the bridge does not expose a cancellation handle.",[s,b,bi]),
  listenerOwnershipAndStaleResults:observed("The store compares the current UUID loadToken before applying a completed fetch, rejecting stale callbacks.",[s]),
  repeatedInputAndIdempotency:inferred("Search and sort are local state changes; repeated selection does not create remote writes or duplicate submissions.","The inspected store mutates local observable state and does not send search/sort mutations.",[s])
},{
  singleStateOwner:pass("The observable store is the sole owner of directory filters and results.",[s]),
  singleAsyncOwner:pass("Provider fetch and profile hydration flow through the existing data bridge and store callback.",[s,b,bi]),
  cancellationAndLifecycleStopDefined:unverified("A stale-result token exists, but explicit cancellation and lifecycle stop are not defined in the inspected source.",[s,bi]),
  staleResultsRejected:pass("The loadToken equality guard rejects callbacks from an earlier load.",[s]),
  repeatedInputIsSafe:unverified("Repeated tap, rapid category change and category-switch races need device interaction tests.",[s])
},[s,b,bi]);
add("focusKeyboardInput",{
  focusOwnerAndInitialFocus:observed("Search focus is owned by PPProviderCompaniesScreen through @FocusState searchFocused; no initial auto-focus is declared.",[s]),
  keyboardAvoidanceSubmitAndDismissal:unknown("Keyboard avoidance, submit behavior and scroll-to-field behavior have not been inspected on device.",[s]),
  errorAndPresentationFocusRestoration:unknown("Focus restoration after retry, sheet dismissal or navigation has not been verified.",[s]),
  touchKeyboardVoiceAndSwitchPaths:unknown("Voice Control, Switch Control and hardware-keyboard paths have not been tested.",[s])
},{
  focusOrderDefined:unverified("The source exposes a search focus state but does not prove the final redesigned focus order.",[s]),
  keyboardDoesNotObscureActions:unverified("Keyboard safe-area behavior needs a native capture with the keyboard visible.",[s]),
  errorFocusAndReturnFocusDefined:unverified("Retry and return-focus behavior needs a runtime test.",[s]),
  alternateInputPathAvailable:unverified("Voice Control, Switch Control and hardware keyboard access are unverified.",[s])
},[s]);
add("scrollSelection",{
  stableIdentityAndSelectionOwner:observed("Provider records are keyed by ownerID; category and mode selections are store-owned.",[s]),
  scrollPositionOwnership:observed("The screen uses a vertical ScrollView and horizontal ScrollViewReader rails; provider grid identity is stable.",[s]),
  refreshLanguageAndRestorationContinuity:unknown("Scroll offset preservation across refresh, locale change, rotation and process restoration has not been tested.",[s])
},{
  stableDomainIdentity:pass("The LazyVGrid uses ownerID identity for provider records.",[s]),
  scrollContinuityDefined:unverified("Scroll position after data refresh and filter change has not been observed on device.",[s]),
  selectionRestorable:unverified("Selection restoration across refresh/locale/process lifecycle has not been verified.",[s])
},[s]);
add("touchErgonomicsSystemGesturesSafeAreas",{
  platformTargetsAndHitRegions:observed("Navigation controls and discovery rail buttons declare 44-point minimum frames in source.",[s]),
  systemGestureCoexistence:observed("The UIKit controller preserves/restores the inherited interactive-pop gesture state.",[s,r]),
  safeAreasBarsAndSystemChrome:observed("The SwiftUI screen uses a top safeAreaInset and the controller owns navigation-bar visibility/restoration.",[s,r]),
  customGestureAlternatives:observed("The inspected discovery controls are native buttons and scroll views; no custom swipe-only action is required.",[s])
},{
  platformTargetAndHitRegionPass:pass("Source declares 44-point minimum control frames; final compact-width hit regions still need device inspection.",[s]),
  gestureAlternativeAvailable:pass("Category and mode changes are exposed as buttons, not gesture-only controls.",[s]),
  systemEdgeGesturesPreserved:pass("Existing interactive-pop gesture ownership remains in the UIKit controller.",[s,r]),
  interactiveContentRespectsSafeAreas:pass("The screen uses safeAreaInset and the host controller retains UIKit bar ownership.",[s,r])
},[s,r]);
add("adaptiveReflowDynamicTypeAX5",{
  compactRegularAndMultitaskingReflow:inferred("The screen has a 1080-point maximum content width and observes horizontal size class.","The source applies a centered maximum width and reads size class; rendered iPad behavior is not available.",[s]),
  dynamicTypeThroughAX5:unknown("AX5 typography and control reflow have not been rendered or measured.",[s]),
  longContentKeyboardAndOrientation:unknown("Long Arabic/English labels, keyboard, rotation and multitasking combinations are unverified.",[s]),
  hierarchyAndActionPriorityPreservation:inferred("The current layout uses relative font styles and flexible frames, but priority under extreme content sizes is not proven.","Relative font styles and flexible containers exist; native reflow still requires device proof.",[s])
},{
  reflowsWithoutClippingOrOverlap:unverified("No compact/regular/AX5 native screenshots are available.",[s]),
  ax5ActionsRemainReachable:unverified("AX5 reachability has not been tested.",[s]),
  longContentRemainsOperable:unverified("Long content and keyboard overlap have not been tested.",[s]),
  orientationAndMultitaskingCovered:unverified("Rotation and iPad multitasking are not runtime-verified.",[s])
},[s]);
add("accessibilitySemanticsFocus",{
  namesValuesTraitsAndActions:observed("Discovery controls expose accessibility labels, hints, identifiers and selected traits in source.",[s]),
  readingOrderAndGrouping:inferred("The screen uses logical SwiftUI stacks and grouped category/filter controls.","Logical stacks and accessibility containers exist, but runtime reading order has not been observed.",[s]),
  focusAnnouncementsErrorsAndRecovery:unknown("VoiceOver announcements and focus movement for empty/error/retry states are unverified.",[s]),
  voiceControlSwitchControlKeyboardAndNonColor:unknown("Voice Control, Switch Control, hardware keyboard and non-color cues need runtime review.",[s])
},{
  semanticControlsOrCompleteCustomSemantics:pass("Primary discovery controls use native Button semantics and declare labels/hints/selected traits.",[s]),
  readingOrderIsIntentional:unverified("The final redesigned reading order and RTL focus traversal need VoiceOver testing.",[s]),
  accessibilityFocusRestorationDefined:unverified("Focus after search clear, retry and navigation has not been verified.",[s]),
  meaningDoesNotDependOnColor:pass("Selected category/mode controls include text and selected traits/checkmark, not color alone.",[s]),
  alternateInputsRemainReachable:unverified("Voice Control, Switch Control and keyboard paths have not been exercised.",[s])
},[s]);
add("rtlMixedScript",{
  logicalLayoutAndReadingOrder:observed("RootView derives locale and layoutDirection from Language.currentLanguageCode(); SwiftUI uses logical stacks.",[s,ar,en]),
  mixedScriptIsolationAndLocaleFormatting:unknown("Mixed Latin provider names, numeric counts and Arabic labels have not been rendered and checked for bidi isolation.",[s,ar,en]),
  directionalSymbolsGesturesAndMotion:unknown("Back chevron, horizontal scroll and selection indicator behavior in RTL need visual/runtime inspection.",[s]),
  liveLanguageChangeAndStateContinuity:unknown("Live locale changes while the directory is open have not been tested.",[s,ar,en])
},{
  logicalDirectionsUsed:pass("The root injects the language-derived layout direction and the screen uses logical SwiftUI layout.",[s]),
  mixedScriptContentProtected:unverified("Latin provider names and numeric identifiers need bidi/VoiceOver inspection in Arabic.",[s,ar,en]),
  directionalAssetsAndTransitionsReviewed:unverified("Directional symbol and motion behavior in both locales is unverified.",[s]),
  rtlAndLtrTaskParity:unverified("Equivalent task completion in Arabic and English has not been tested.",[s,ar,en])
},[s,ar,en]);
add("feedbackPermissionsRecovery",{
  processingSuccessAndFailureFeedback:observed("The store exposes loading, loaded, empty and failed phases; category/mode selection uses selection haptics.",[s]),
  permissionAndPrivacyContext:observed("The inspected provider discovery screen does not request device permissions.",[s]),
  destructiveConfirmationUndoAndDataLoss:observed("No destructive or irreversible action is present in the provider discovery chrome.",[s]),
  offlineErrorAndRetryRecovery:inferred("A failed provider fetch exposes a retry action, but offline messaging and recovery timing are not runtime-tested.","The source has a failed phase and retry closure; network interruption is not tested.",[s,bi])
},{
  processingPreventsDuplicateActions:pass("Search, category and sort controls are local state updates and do not submit a remote mutation.",[s]),
  permissionsAreContextualAndHonest:pass("No device permission request is introduced by this screen.",[s]),
  destructiveRecoveryIsDefined:pass("No destructive action or irreversible data mutation exists in this screen scope.",[s]),
  errorsHaveReachableRecovery:unverified("The retry action exists in source, but failure and recovery need a device test.",[s])
},[s,bi]);
add("nativeComponentsDesignTokensDarkContrast",{
  nativeComponentChoicesAndExceptions:observed("The screen uses SwiftUI ScrollView, Button, Menu, LazyVGrid and UIHostingController rather than a custom navigation stack.",[s]),
  designTokenOwnership:observed("Spacing, colors and typography bind to PP design-system semantic tokens and Beiruti font roles.",[s,t,ds]),
  darkModeAndIncreasedContrast:inferred("Semantic PP colors and colorSchemeContrast are used in the screen controls, but full dark-mode coverage is not device-proven.","Source semantic tokens and increased-contrast branches exist; no full appearance matrix was captured.",[s,ds]),
  materialsReduceTransparencyAndAppearanceFallbacks:unknown("Reduce Transparency behavior and full-surface dark-mode fallback have not been verified.",[s,ds])
},{
  nativePrimitivesPreferredWhenSemanticsFit:pass("Native SwiftUI buttons, scroll views, menu and grid are already used.",[s]),
  tokensAreSourceBound:pass("The source uses PPSpace and pp semantic color tokens from the current design system.",[s,t,ds]),
  darkModeIsCovered:unverified("Dark-mode rendering across the complete discovery screen has not been captured.",[s,ds]),
  increasedContrastIsCovered:pass("The category and discovery rails include increased-contrast border/indicator treatments.",[s]),
  reduceTransparencyFallbackIsCovered:unverified("Reduce Transparency behavior across all chrome has not been observed.",[s,ds])
},[s,t,ds]);
const contract = {
 schemaVersion:"8.0",
 target:{id:"PPProviderCompaniesScreen",platform:"ios",deploymentTarget:"15.0"},
 sourceEvidence:evidence,
 domains:D
};
fs.writeFileSync(dir+"/native-ux-contract.json",JSON.stringify(contract,null,2)+"\n");
console.log(JSON.stringify({domains:Object.keys(D).length,sourceEvidence:evidence.length,requiredDomainKeys:Object.keys(NATIVE_UX_DOMAIN_CONTRACTS)},null,2));
