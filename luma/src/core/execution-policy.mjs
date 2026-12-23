export const PREFERRED_IOS_DEVICE_MODEL = "iPhone 13 Pro Max";
export const USAGE_GUARD_ENV = "SWIFTYMAX_NEXTGEN_V8_REMAINING_USAGE_PERCENT";
export const USAGE_SKIP_THRESHOLD = 20;

function parseUsage(value) {
  if (value === undefined || value === null || value === "") return null;
  const numeric = typeof value === "number" ? value : Number(value);
  if (!Number.isFinite(numeric) || numeric < 0 || numeric > 100) {
    throw new Error(`${USAGE_GUARD_ENV} must be a number from 0 to 100`);
  }
  return numeric;
}

export function reservesXcode(root, policy) {
  return /(?:^|\/)(?:PurePetsProjects|Pure Pets (?:Users IOS|Admin|Pro IOS))(?:\/|$)/iu.test(root ?? "")
    || policy === "user-owned" || policy === "gui-only";
}

export function resolveExecutionPolicy(options = {}) {
  const remainingUsagePercent = parseUsage(options.remainingUsagePercent);
  const skipTests = remainingUsagePercent !== null && remainingUsagePercent <= USAGE_SKIP_THRESHOLD;
  const devices = Array.isArray(options.connectedDevices) ? options.connectedDevices : [];
  const platform = options.platform ?? "ios";
  const reserved = platform !== "android" && reservesXcode(options.projectRoot, options.xcodePolicy);
  const physical = devices.filter((device) => device?.connected === true && device?.kind === "physical"
    && (platform === "android" ? device.platform === "android" : platform === "ipados" ? device.platform === "ipados" : platform === "ios" && (!device.platform || device.platform === "ios")));
  const preferred = platform === "ios" ? physical.find((device) => device.model === PREFERRED_IOS_DEVICE_MODEL) ?? null : null;
  const selectedDevice = preferred ?? physical[0] ?? null;
  const usesDefaultDerivedData = options.derivedDataPath === undefined
    || options.derivedDataPath === null
    || options.derivedDataPath === "";
  return {
    remainingUsagePercent,
    usageKnown: remainingUsagePercent !== null,
    skipTests,
    testingStatus: reserved ? "SOURCE_ONLY" : skipTests ? "BLOCKED/UNVERIFIED" : "ELIGIBLE_TO_RUN",
    skipReason: skipTests ? `Trusted remaining usage is ${remainingUsagePercent}%, at or below ${USAGE_SKIP_THRESHOLD}%` : null,
    simulatorAllowed: false,
    preferredDeviceModel: platform === "ios" ? PREFERRED_IOS_DEVICE_MODEL : null,
    platform,
    selectedDevice,
    physicalDeviceReady: Boolean(selectedDevice),
    deviceStatus: selectedDevice ? "CONNECTED_PHYSICAL_DEVICE" : "BLOCKED/UNVERIFIED",
    defaultDerivedDataOnly: true,
    usesDefaultDerivedData,
    nativeBuildAllowed: !reserved && Boolean(selectedDevice) && (platform === "android" || usesDefaultDerivedData) && !skipTests,
    buildDestinationStatus: reserved ? "USER_OWNED_GUI" : platform === "android" ? "ANDROID_NATIVE_BUILD" : usesDefaultDerivedData ? "XCODE_DEFAULT_DERIVED_DATA" : "BLOCKED/UNVERIFIED",
  };
}

export function executionPolicyFromEnvironment(environment = process.env, connectedDevices = []) {
  return resolveExecutionPolicy({
    remainingUsagePercent: environment[USAGE_GUARD_ENV],
    connectedDevices,
  });
}

/** Bound inspection and invention without converting an unverified gate into a pass. */
export function resolveInventionExecutionPolicy(strategy, capabilities, quality) {
  return {
    inspection: "Read the smallest source/brand/behavior owner chain; reuse current observations until a dependency changes.",
    maximumConcepts: strategy.maximumConcepts,
    maximumRounds: strategy.maximumRounds,
    maximumCorrectionPasses: strategy.maximumCorrectionPasses,
    correctionPolicy: "Repair concrete defects within the active task budget; stop with exact unresolved gates when the budget is exhausted.",
    directImplementation: quality?.readyForPrototype === true && strategy.supremeRequired !== true,
    supremeArtifactVerificationRequired: strategy.supremeRequired === true,
    modelJudgmentRequired: strategy.minimumConcepts > 0,
    renderedJudgmentRequired: true,
    renderStatus: capabilities.renderer && capabilities.imageInspection ? "HOST_CAPABILITY_DECLARED" : "BLOCKED/UNVERIFIED",
    nativeRuntimeStatus: capabilities.deviceRuntime ? "HOST_CAPABILITY_DECLARED" : "BLOCKED/UNVERIFIED",
    skippedChecksMayPass: false,
    nativeExecutionAuthority: "Existing repository/user authorization and physical-device/default-DerivedData restrictions remain authoritative.",
  };
}
