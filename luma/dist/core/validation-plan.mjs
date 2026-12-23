export const DEFAULT_MODE = "redesign";

const MODES = new Set(["implement", "redesign", "refactor", "review", "animate", "audit", "spec"]);
const CAPABILITY_KEYS = Object.freeze([
  "browserCapture",
  "browserDomInspection",
  "responsiveViewportControl",
  "localRenderer",
  "imageInspection",
  "physicalDeviceCapture",
  "accessibilityRuntime",
  "motionCapture",
  "performanceProfiler",
  "brandAssetAccess",
]);

function isRecord(value) {
  return Boolean(value) && typeof value === "object" && !Array.isArray(value);
}

function normalizedCapabilities(value, errors) {
  const source = isRecord(value) ? value : {};
  if (value !== undefined && !isRecord(value)) errors.push("request.capabilities must be an object when supplied");
  return Object.fromEntries(CAPABILITY_KEYS.map((key) => {
    if (source[key] !== undefined && typeof source[key] !== "boolean") {
      errors.push(`request.capabilities.${key} must be boolean when supplied`);
    }
    return [key, source[key] === true];
  }));
}

function addUnique(target, value) {
  if (!target.includes(value)) target.push(value);
}

/**
 * Selects a truthful visual-validation path from explicitly declared host
 * capabilities. It never assumes that an MCP, Browser, renderer, device, or
 * accessibility inspector is available merely because a design request needs it.
 */
export function planVisualValidation(input = {}) {
  const errors = [];
  const request = isRecord(input.request) ? input.request : input;
  if (!isRecord(request)) {
    return {
      validInput: false,
      mode: DEFAULT_MODE,
      status: "BLOCKED/UNVERIFIED",
      errors: ["visual validation request must be an object"],
      blockers: ["No validation target was supplied"],
      plan: [],
    };
  }

  const target = isRecord(request.target) ? request.target : {};
  if (!isRecord(request.target)) errors.push("request.target must be an object");
  const platform = typeof target.platform === "string" ? target.platform : "unknown";
  if (!["ios", "ipados", "android", "web", "other"].includes(platform)) {
    errors.push("request.target.platform must be ios, ipados, android, web, or other");
  }
  const mode = request.mode ?? DEFAULT_MODE;
  if (!MODES.has(mode)) errors.push("request.mode must be a supported SwiftyMax mode");
  const capabilities = normalizedCapabilities(request.capabilities, errors);
  const blockers = [];
  const recommendedTools = [];
  const plan = [
    "Freeze the current surface, behavior ledger, content states, brand sources, and intended viewport matrix.",
    "Capture the baseline before implementation when the mode is redesign; mark a missing baseline rather than recreating one from memory.",
    "Render the candidate in named states, inspect the actual pixels, then record the visual-review bundle before proof.",
  ];

  if (mode === "redesign" && target.hasBaseline !== true) {
    addUnique(blockers, "Redesign mode requires an observed baseline screenshot or an explicit baseline-unavailable record");
  }
  if (!capabilities.imageInspection) {
    addUnique(blockers, "No image-inspection path is available; image files alone cannot establish composition or hierarchy quality");
  }
  if (target.requiresBrandAssets === true && !capabilities.brandAssetAccess) {
    addUnique(blockers, "Verified brand token and logo assets are not accessible");
  }

  if (platform === "web") {
    if (!capabilities.localRenderer && !capabilities.browserCapture) {
      addUnique(blockers, "No local or browser renderer is available for the web candidate");
    }
    for (const [capability, message] of [
      ["browserCapture", "No browser screenshot path is available for the web candidate"],
      ["browserDomInspection", "No DOM/accessibility-tree inspection path is available for the web candidate"],
      ["responsiveViewportControl", "No responsive viewport-control path is available for the web candidate"],
    ]) {
      if (!capabilities[capability]) addUnique(blockers, message);
    }
    recommendedTools.push("Browser: rendered screenshots, DOM inspection, and responsive viewport captures");
    plan.push("Exercise interaction, error, empty, and recovery states in the browser; pair screenshots with DOM and accessibility evidence.");
  } else if (platform === "ios" || platform === "ipados") {
    for (const [capability, message] of [
      ["physicalDeviceCapture", "No connected physical-device capture path is available for this native Apple target"],
      ["accessibilityRuntime", "No runtime assistive-technology path is available for this native Apple target"],
      ["motionCapture", "No motion/interruption capture path is available for this native Apple target"],
      ["performanceProfiler", "No required-device performance measurement path is available for this native Apple target"],
    ]) {
      if (!capabilities[capability]) addUnique(blockers, message);
    }
    recommendedTools.push("Xcode device workflow: physical-device build, capture, accessibility, motion, and performance evidence");
    if (capabilities.browserCapture) {
      recommendedTools.push("Browser: supplementary decision-board comparison only; never a substitute for native runtime proof");
    }
    plan.push("Use the connected physical iPhone or iPad only; a simulator or web preview cannot close native evidence gates.");
  } else if (platform === "android") {
    for (const [capability, message] of [
      ["physicalDeviceCapture", "No connected Android device capture path is available for native Android runtime proof"],
      ["accessibilityRuntime", "No Android TalkBack and semantics runtime inspection path is available"],
      ["motionCapture", "No native Android Compose motion and interruption capture path is available"],
      ["performanceProfiler", "No Android device frame-time and performance measurement path is available"],
    ]) {
      if (!capabilities[capability]) addUnique(blockers, message);
    }
    recommendedTools.push("Android Studio / Gradle / adb: Kotlin build, device screenshots, TalkBack, font scaling, motion and profiler evidence");
    if (capabilities.browserCapture) {
      recommendedTools.push("Browser: supplementary concept comparison only, never native Android device verification");
    }
    plan.push("Capture real Android states across Arabic RTL/English LTR, light/dark, TalkBack, 1x/1.5x/2x font scale and actual navigation/IME; source hints and emulators cannot alone certify physical-device behavior.");
  } else {
    if (!capabilities.localRenderer && !capabilities.browserCapture) {
      addUnique(blockers, "No renderer or capture path is available for the target");
    }
    plan.push("Choose the closest real renderer and document which target-only gates remain unverified.");
  }

  if (target.requiresArabicEnglish === true) {
    plan.push("Capture authored Arabic RTL and English LTR compositions with mixed-script content at compact and regular widths.");
  }
  if (target.requiresMotion === true) {
    plan.push("Capture start, interruption, completion, and Reduce Motion equivalents; static screenshots cannot prove motion behavior.");
  }

  return {
    validInput: errors.length === 0,
    mode,
    defaultMode: DEFAULT_MODE,
    status: errors.length || blockers.length ? "BLOCKED/UNVERIFIED" : "READY_FOR_RENDERED_VALIDATION",
    platform,
    capabilities,
    recommendedTools,
    blockers,
    plan,
    errors,
    nativeProofBoundary: platform === "ios" || platform === "ipados"
      ? "Requires current physical-device evidence; browser evidence remains supplementary"
      : platform === "android"
        ? "Requires current Android device captures, TalkBack, font scaling, native behavior and performance evidence; browser evidence remains supplementary"
        : "Requires current renderer, responsive, and accessibility evidence",
  };
}
