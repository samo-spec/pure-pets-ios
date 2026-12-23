import {swiftScopeHints, blockingCall} from "./swift-scope.mjs";
import { spawnSync } from "node:child_process";

const MAX_SOURCE_BYTES = 1_000_000;

export const ANALYZER_CLASSIFICATION = "STATIC_HINT";

export const ADVERSARIAL_FINDING_IDS = Object.freeze([
  "mutable-index-identity",
  "unstable-uuid-in-render",
  "state-reference-ownership",
  "duplicate-declaration",
  "broad-animation",
  "decorative-infinite-animation",
  "reduce-motion-missing",
  "detached-task",
  "unstructured-task",
  "cancellation-missing",
  "main-thread-blocking",
  "unsafe-force-operation",
  "hardcoded-user-facing-string",
  "physical-direction-layout",
  "accessibility-name-missing",
  "gesture-only-essential-action",
  "availability-guard-missing",
  "excessive-compositing",
  "double-ui-ownership",
  "objc-bridge-selector-risk",
]);

/**
 * Deployment-sensitive Apple API surface. Using any of these without a visible
 * availability guard is a review hint, because the symbol does not exist on
 * every deployment target a project may still support.
 */
export const DEPLOYMENT_SENSITIVE_APIS = Object.freeze([
  "PhaseAnimator",
  "KeyframeAnimator",
  "NavigationTransition",
  "ContentUnavailableView",
  "glassEffect",
  "phaseAnimator",
  "keyframeAnimator",
  "navigationTransition",
  "scrollTargetBehavior",
  "scrollTargetLayout",
  "scrollPosition",
  "scrollTransition",
  "containerRelativeFrame",
  "sensoryFeedback",
  "symbolEffect",
  "contentTransition",
  "onGeometryChange",
  "defaultScrollAnchor",
  "safeAreaPadding",
  "inspector",
  "buttonStyle(.glass",
]);

const DEPLOYMENT_SENSITIVE_PATTERN = new RegExp(
  DEPLOYMENT_SENSITIVE_APIS
    .map((name) => (/^[A-Z]/.test(name) ? `\\b${name}\\b` : `\\.${name.replace(/[.()]/gu, (character) => `\\${character}`)}`))
    .join("|"),
  "u",
);

function stripComments(source) {
  let output = "";
  let index = 0;
  let state = "code";
  while (index < source.length) {
    const current = source[index];
    const next = source[index + 1];
    if (state === "code" && current === "/" && next === "/") {
      output += "  ";
      index += 2;
      state = "line-comment";
      continue;
    }
    if (state === "code" && current === "/" && next === "*") {
      output += "  ";
      index += 2;
      state = "block-comment";
      continue;
    }
    if (state === "line-comment") {
      if (current === "\n") {
        output += "\n";
        state = "code";
      } else output += " ";
      index += 1;
      continue;
    }
    if (state === "block-comment") {
      if (current === "*" && next === "/") {
        output += "  ";
        index += 2;
        state = "code";
      } else {
        output += current === "\n" ? "\n" : " ";
        index += 1;
      }
      continue;
    }
    if (current === '"') {
      output += current;
      index += 1;
      while (index < source.length) {
        const stringCharacter = source[index];
        output += stringCharacter;
        index += 1;
        if (stringCharacter === "\\" && index < source.length) {
          output += source[index];
          index += 1;
        } else if (stringCharacter === '"') break;
      }
      continue;
    }
    output += current;
    index += 1;
  }
  return output;
}

function maskStrings(source) {
  let output = "";
  let index = 0;
  while (index < source.length) {
    if (source[index] !== '"') {
      output += source[index];
      index += 1;
      continue;
    }
    output += '"';
    index += 1;
    while (index < source.length) {
      const character = source[index];
      if (character === "\n") output += "\n";
      else output += " ";
      index += 1;
      if (character === "\\" && index < source.length) {
        output += source[index] === "\n" ? "\n" : " ";
        index += 1;
      } else if (character === '"') break;
    }
  }
  return output;
}

function lineNumber(source, index) {
  return source.slice(0, Math.max(0, index)).split("\n").length;
}

function detectLanguage(source, requestedLanguage) {
  if (requestedLanguage !== "auto") return requestedLanguage;
  if (/@interface\b|@implementation\b|#import\s+[<"]/.test(source)) return "objective-c";
  if (/\bUIViewController\b|\bNSLayoutConstraint\b|\bUIHostingController\b/.test(source) && !/\bSwiftUI\b|:\s*View\b/.test(source)) return "uikit-swift";
  return "swiftui";
}

function renderBodyRanges(source) {
  const ranges = [];
  for (const body of source.matchAll(/\bvar\s+body\s*:\s*some\s+View\s*\{/g)) {
    const start = body.index;
    let depth = 0;
    let end = source.length;
    for (let index = source.indexOf("{", start); index < source.length; index += 1) {
      if (source[index] === "{") depth += 1;
      if (source[index] === "}") {
        depth -= 1;
        if (depth === 0) {
          end = index + 1;
          break;
        }
      }
    }
    ranges.push({ start, end, text: source.slice(start, end) });
  }
  return ranges;
}

function literalLooksLikeLocalizationKey(value) {
  return /^[a-z0-9]+(?:[._-][a-z0-9]+)+$/.test(value);
}

function findHardcodedString(source) {
  const pattern = /\b(?:Text|Label|Button|navigationTitle|alert)\s*\(\s*"((?:\\.|[^"\\])*)"/g;
  for (const match of source.matchAll(pattern)) {
    if (!literalLooksLikeLocalizationKey(match[1]) && match[1].trim()) return match;
  }
  return null;
}

function callContainsValueArgument(source, start) {
  const opening = source.indexOf("(", start);
  if (opening < 0) return false;
  let depth = 0;
  for (let index = opening; index < source.length; index += 1) {
    if (source[index] === "(") depth += 1;
    if (source[index] === ")") {
      depth -= 1;
      if (depth === 0) return /,\s*value\s*:/.test(source.slice(opening, index + 1));
    }
  }
  return false;
}

const MOTION_API_PATTERNS = Object.freeze([
  { family: "swiftui-animation-modifier", pattern: /\.animation\s*\(/g },
  { family: "swiftui-with-animation", pattern: /\bwithAnimation\s*(?:\(|\{)/g },
  { family: "swiftui-transaction-constructor", pattern: /\bTransaction\s*\(\s*animation\s*:/g },
  {
    family: "swiftui-transaction-assignment",
    pattern: /\b(?:let|var)\s+([A-Za-z_]\w*)\s*=\s*Transaction\s*\([^)]*\)[\s\S]{0,320}?\b\1\s*\.\s*animation\s*=/g,
  },
  {
    family: "swiftui-transaction-modifier",
    pattern: /\.transaction\s*\{[\s\S]{0,320}?\b(?:[A-Za-z_]\w*|\$0)\s*\.\s*animation\s*=/g,
  },
  { family: "swiftui-transition", pattern: /\.(?:transition|contentTransition)\s*\(/g },
  { family: "swiftui-navigation-transition", pattern: /\.navigationTransition\s*\(/g },
  { family: "swiftui-matched-geometry", pattern: /\.matchedGeometryEffect\s*\(/g },
  { family: "swiftui-animation-timeline", pattern: /\bTimelineView\s*\(\s*\.animation\b/g },
  { family: "swiftui-symbol-effect", pattern: /\.symbolEffect\s*\(/g },
  { family: "swiftui-scroll-transition", pattern: /\.scrollTransition\b/g },
  { family: "swiftui-phase-modifier", pattern: /\.phaseAnimator\s*\(/g },
  { family: "swiftui-keyframe-modifier", pattern: /\.keyframeAnimator\s*\(/g },
  { family: "swiftui-animator-view", pattern: /\b(?:PhaseAnimator|KeyframeAnimator)\s*\(/g },
  { family: "swiftui-repeat", pattern: /\.repeatForever\s*\(/g },
  { family: "uikit-swift", pattern: /\bUIView\s*\.\s*(?:animate|animateKeyframes|transition)\s*\(/g },
  {
    family: "uikit-objective-c",
    pattern: /\[\s*UIView\s+(?:animateWithDuration|animateKeyframesWithDuration|transitionWithView)\s*:/g,
  },
  { family: "uikit-property-animator", pattern: /\bUIViewPropertyAnimator\b/g },
  {
    family: "uikit-view-controller-transition",
    pattern: /\b(?:UIViewControllerAnimatedTransitioning|UIViewControllerInteractiveTransitioning|UIPercentDrivenInteractiveTransition)\b|\btransitioningDelegate\s*=|\banimationController\s*\(|\binteractionControllerForPresentation\s*\(/g,
  },
  { family: "core-animation", pattern: /\b(?:CABasicAnimation|CAKeyframeAnimation|CAAnimationGroup|CASpringAnimation|CATransition)\b/g },
  { family: "display-link", pattern: /\bCADisplayLink\b/g },
]);

const MOTION_LIFECYCLE_PATTERN = /\bonDisappear\b|\bview(?:Will|Did)Disappear\b|\bdidMoveToWindow\b|\bwillMove\s*\(\s*toWindow|\bdeinit\b|\bscenePhase\b|\bapplicationDidEnterBackground\b/;
const MOTION_STOP_PATTERN = /\.invalidate\s*\(|\bremoveAllAnimations\s*\(|\bremoveAnimation\s*\(|\bstopAnimation\s*\(|\bpauseAnimation\s*\(|\.isPaused\s*=\s*true\b|\brepeatCount\s*=\s*0(?:\.0+)?\b|\.animation\s*=\s*nil\b/;
const SEMANTIC_REDUCE_MOTION_PATTERNS = Object.freeze([
  /\b(?:if|guard)\b[^\n{]{0,240}\bUIAccessibility\s*\.\s*isReduceMotionEnabled\b/,
  /\b(?:if|guard)\b[^\n{]{0,240}\bUIAccessibilityIsReduceMotionEnabled\s*\(\s*\)/,
  /\bUIAccessibility\s*\.\s*isReduceMotionEnabled\s*\?\s*(?:nil|\.none|\.identity|0(?:\.0+)?)\s*:/,
  /\bUIAccessibilityIsReduceMotionEnabled\s*\(\s*\)\s*\?\s*(?:nil|\.none|\.identity|0(?:\.0+)?)\s*:/,
  /\b(?:if|guard)\s*\(?\s*!?\s*(?:self\s*\.\s*)?(?:reduceMotion|isReduceMotionEnabled)\b/,
  /\b(?:reduceMotion|isReduceMotionEnabled)\s*\?\s*(?:nil|\.none|\.identity|0(?:\.0+)?)\s*:/,
  /!\s*(?:self\s*\.\s*)?(?:reduceMotion|isReduceMotionEnabled)\b/,
]);
const MOTION_REVIEW_RADIUS = 1_600;

function motionMatchIsDisabled(source, match) {
  const local = source.slice(match.index, match.index + 420);
  if (match.family === "swiftui-animation-modifier"
    && (/^\.animation\s*\(\s*nil\b/.test(local) || /^\.animation\s*\(\s*paused\s*:/.test(local))) return true;
  if (match.family === "swiftui-with-animation" && /^withAnimation\s*\(\s*nil\b/.test(local)) return true;
  if (match.family === "swiftui-transaction-constructor" && /^Transaction\s*\(\s*animation\s*:\s*nil\b/.test(local)) return true;
  if (match.family === "swiftui-transaction-assignment" || match.family === "swiftui-transaction-modifier") {
    if (/\.animation\s*=\s*nil\b/.test(local)) return true;
  }
  if (match.family === "swiftui-transition" && /^\.(?:transition|contentTransition)\s*\(\s*\.identity\b/.test(local)) return true;
  if (match.family === "swiftui-animation-timeline" && /\bpaused\s*:\s*true\b/.test(local)) return true;
  if ((match.family === "uikit-swift" || match.family === "uikit-objective-c")
    && /\b(?:withDuration|duration)\s*:\s*0(?:\.0+)?(?![\d.])/.test(local.slice(0, 220))) return true;
  return false;
}

function meaningfulMotionOccurrences(source) {
  const matches = [];
  for (const definition of MOTION_API_PATTERNS) {
    const pattern = new RegExp(definition.pattern.source, definition.pattern.flags);
    for (const match of source.matchAll(pattern)) {
      const occurrence = { family: definition.family, index: match.index, text: match[0] };
      if (!motionMatchIsDisabled(source, occurrence)) matches.push(occurrence);
    }
  }
  return matches.sort((left, right) => left.index - right.index || left.family.localeCompare(right.family, "en"));
}

function firstPatternMatch(source, patterns) {
  let first = null;
  for (const patternValue of patterns) {
    const pattern = new RegExp(patternValue.source, patternValue.flags.replace("g", ""));
    const match = pattern.exec(source);
    if (match && (!first || match.index < first.index)) first = match;
  }
  return first;
}

function displayLinkOwner(source, index) {
  const local = source.slice(Math.max(0, index - 220), Math.min(source.length, index + 320));
  const patterns = [
    /(?:\blet|\bvar)\s+(?:self\s*\.\s*)?([A-Za-z_]\w*)[^=\n]{0,120}=\s*CADisplayLink\b/,
    /(?:self\s*\.\s*)?([A-Za-z_]\w*)\s*=\s*CADisplayLink\b/,
    /CADisplayLink\s*\*\s*([A-Za-z_]\w*)\s*=/,
  ];
  for (const pattern of patterns) {
    const match = pattern.exec(local);
    if (match) return match[1];
  }
  return null;
}

function findRepeatingMotion(source) {
  const definitions = [
    { family: "swiftui-repeat", pattern: /\.repeatForever\s*\(/ },
    { family: "autoreverse", pattern: /\bautoreverses\s*:\s*true\b/ },
    { family: "uikit-repeat", pattern: /\boptions\s*:\s*\[[^\]]*\.(?:repeat|autoreverse)\b/ },
    { family: "uikit-repeat", pattern: /\bUIViewAnimationOption(?:Repeat|Autoreverse)\b/ },
    { family: "core-animation-repeat", pattern: /\brepeatCount\s*=\s*(?:\.infinity\b|Float\.infinity\b|HUGE_VALF\b|(?:[2-9]|[1-9]\d+)\b)/ },
    { family: "symbol-repeat", pattern: /\.symbolEffect\s*\([\s\S]{0,260}?\.repeating\b/ },
    { family: "display-link", pattern: /\bCADisplayLink\b/ },
  ];
  let first = null;
  for (const definition of definitions) {
    const match = definition.pattern.exec(source);
    if (match && (!first || match.index < first.index)) {
      first = {
        family: definition.family,
        index: match.index,
        text: match[0],
        owner: definition.family === "display-link" ? displayLinkOwner(source, match.index) : null,
      };
    }
  }
  return first;
}

function containingDeclarationBounds(source, index) {
  let nestedClosures = 0;
  for (let cursor = index - 1; cursor >= 0; cursor -= 1) {
    if (source[cursor] === "}") {
      nestedClosures += 1;
      continue;
    }
    if (source[cursor] !== "{") continue;
    if (nestedClosures > 0) {
      nestedClosures -= 1;
      continue;
    }
    const prefix = source.slice(Math.max(0, cursor - 500), cursor);
    if (!/(?:\bfunc\s+[A-Za-z_]\w*[^{]*|\b(?:var|subscript)\s+body\b[^{]*|\b(?:class|struct|actor|extension)\b[^{]*)$/u.test(prefix)) continue;
    let depth = 1;
    for (let end = cursor + 1; end < source.length; end += 1) {
      if (source[end] === "{") depth += 1;
      else if (source[end] === "}") depth -= 1;
      if (depth === 0) return { start: cursor + 1, end };
    }
  }
  return null;
}

function localMotionWindow(source, index, radius = MOTION_REVIEW_RADIUS) {
  const bounds = containingDeclarationBounds(source, index);
  const start = Math.max(bounds?.start ?? 0, index - radius);
  const end = Math.min(bounds?.end ?? source.length, index + radius);
  return source.slice(start, end);
}

function hasSemanticReduceMotionPath(source, occurrence) {
  const local = localMotionWindow(source, occurrence.index);
  return SEMANTIC_REDUCE_MOTION_PATTERNS.some((pattern) => pattern.test(local));
}

function escapedPattern(value) {
  return String(value).replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
}

function hasPairedRepeatingMotionStop(source, repeatingMotion) {
  const local = repeatingMotion.family === "display-link"
    ? source.slice(Math.max(0, repeatingMotion.index - 6_000), Math.min(source.length, repeatingMotion.index + 6_000))
    : localMotionWindow(source, repeatingMotion.index, 1_600);
  if (!MOTION_LIFECYCLE_PATTERN.test(local)) return false;
  if (repeatingMotion.family !== "display-link") return MOTION_STOP_PATTERN.test(local);
  if (!repeatingMotion.owner) return false;
  const owner = escapedPattern(repeatingMotion.owner);
  const ownedStopPatterns = [
    new RegExp(`(?:\\bself\\s*\\.\\s*)?\\b${owner}\\s*[?!]?\\s*\\.\\s*(?:invalidate|removeAllAnimations|removeAnimation|stopAnimation|pauseAnimation)\\s*\\(`),
    new RegExp(`\\[\\s*(?:self\\s*\\.\\s*)?${owner}\\s+(?:invalidate|removeAllAnimations|removeAnimation|stopAnimation|pauseAnimation)\\b`),
    new RegExp(`(?:\\bself\\s*\\.\\s*)?\\b${owner}\\s*[?!]?\\s*\\.\\s*isPaused\\s*=\\s*true\\b`),
  ];
  for (const lifecycle of local.matchAll(new RegExp(MOTION_LIFECYCLE_PATTERN.source, "g"))) {
    const lifecycleBody = local.slice(lifecycle.index, lifecycle.index + 1_600);
    if (ownedStopPatterns.some((pattern) => pattern.test(lifecycleBody))) return true;
  }
  return false;
}

function findObviouslyInfiniteMotion(source) {
  return firstPatternMatch(source, [
    /\.repeatForever\s*\(/,
    /\boptions\s*:\s*\[[^\]]*\.repeat\b/,
    /\bUIViewAnimationOptionRepeat\b/,
    /\brepeatCount\s*=\s*(?:\.infinity\b|Float\.infinity\b|HUGE_VALF\b)/,
    /\.symbolEffect\s*\([\s\S]{0,260}?\.repeating\b/,
  ]);
}

function explicitDurationMatches(source, motionOccurrences) {
  const number = "((?:\\d+(?:\\.\\d*)?|\\.\\d+))";
  const patterns = [
    new RegExp(`\\.(?:linear|easeIn|easeOut|easeInOut|spring|snappy|smooth|bouncy)\\s*\\([^)]{0,260}?\\bduration\\s*:\\s*${number}`, "g"),
    new RegExp(`\\bAnimation\\s*\\.\\s*timingCurve\\s*\\([^)]{0,360}?\\bduration\\s*:\\s*${number}`, "g"),
    new RegExp(`\\bUIView\\s*\\.\\s*(?:animate|animateKeyframes)\\s*\\(\\s*withDuration\\s*:\\s*${number}`, "g"),
    new RegExp(`\\bUIView\\s*\\.\\s*transition\\s*\\([^)]{0,260}?\\bduration\\s*:\\s*${number}`, "g"),
    new RegExp(`\\bUIViewPropertyAnimator\\s*\\(\\s*duration\\s*:\\s*${number}`, "g"),
    new RegExp(`\\[\\s*UIView\\s+(?:animateWithDuration|animateKeyframesWithDuration)\\s*:\\s*${number}`, "g"),
    new RegExp(`\\[\\s*UIView\\s+transitionWithView\\s*:[\\s\\S]{0,220}?\\bduration\\s*:\\s*${number}`, "g"),
    new RegExp(`\\binitWithDuration\\s*:\\s*${number}`, "g"),
    new RegExp(`\\bsetAnimationDuration\\s*\\(?\\s*${number}`, "g"),
  ];
  const matches = [];
  for (const pattern of patterns) {
    for (const match of source.matchAll(pattern)) matches.push({ index: match.index, value: Number(match[1]), text: match[1] });
  }

  const caDuration = new RegExp(`\\b[A-Za-z_]\\w*\\s*\\.\\s*duration\\s*=\\s*${number}`, "g");
  for (const match of source.matchAll(caDuration)) {
    const related = motionOccurrences.some((occurrence) => occurrence.family === "core-animation" && Math.abs(occurrence.index - match.index) <= 1_200);
    if (related) matches.push({ index: match.index, value: Number(match[1]), text: match[1] });
  }
  return matches
    .filter((match) => motionOccurrences.some((occurrence) => Math.abs(occurrence.index - match.index) <= 1_200))
    .sort((left, right) => left.index - right.index);
}

function findAnimatedLayoutMutation(source) {
  return firstPatternMatch(source, [
    /\bwithAnimation\s*(?:\([^)]*\))?\s*\{[\s\S]{0,900}?(?:\.frame\s*=|\.bounds\s*=|\.constant\s*=|\blayoutIfNeeded\s*\()/,
    /\bUIView\s*\.\s*(?:animate|animateKeyframes|transition)\s*\([\s\S]{0,1200}?(?:\.frame\s*=|\.bounds\s*=|\.constant\s*=|\blayoutIfNeeded\s*\()/,
    /\[\s*UIView\s+(?:animateWithDuration|animateKeyframesWithDuration|transitionWithView)\s*:[\s\S]{0,1200}?(?:\bsetFrame\s*:|\.frame\s*=|\.bounds\s*=|\.constant\s*=|\blayoutIfNeeded\b)/,
    /\.frame\s*\([\s\S]{0,320}?\.animation\s*\(/,
    /\.animation\s*\([^)]{0,320}\)[\s\S]{0,320}?\.frame\s*\(/,
    /\bCADisplayLink\b[\s\S]{0,1000}?(?:\.frame\s*=|\.bounds\s*=|\.constant\s*=|\blayoutIfNeeded\s*\()/,
  ]);
}

function findScaleZeroNearMotion(source, motionOccurrences) {
  const scalePatterns = [
    /\.scaleEffect\s*\(\s*(?:x\s*:\s*)?0(?:\.0+)?(?![\d.])/g,
    /\bCGAffineTransform\s*\(\s*scaleX\s*:\s*0(?:\.0+)?(?![\d.])\s*,\s*y\s*:\s*0(?:\.0+)?(?![\d.])/g,
    /\bCGAffineTransformMakeScale\s*\(\s*0(?:\.0+)?(?![\d.])\s*,\s*0(?:\.0+)?(?![\d.])/g,
    /\bCATransform3DMakeScale\s*\(\s*0(?:\.0+)?(?![\d.])\s*,\s*0(?:\.0+)?(?![\d.])/g,
  ];
  for (const pattern of scalePatterns) {
    for (const match of source.matchAll(pattern)) {
      if (motionOccurrences.some((occurrence) => Math.abs(occurrence.index - match.index) <= 900)) return match;
    }
  }
  return null;
}

function validateSwiftSyntax(source) {
  const result = spawnSync("swiftc", ["-frontend", "-parse", "-"], {
    input: source,
    encoding: "utf8",
    timeout: 20_000,
    maxBuffer: 1_000_000,
  });
  const errorCode = /** @type {{ code?: string } | undefined} */ (result.error)?.code;
  if (errorCode === "ENOENT") {
    return { status: "UNAVAILABLE", compiler: "swiftc", phase: "parse-only", targetCertified: false,
      errors: ["Swift compiler was not found on this host"] };
  }
  if (errorCode === "ETIMEDOUT") {
    return { status: "TIMEOUT", compiler: "swiftc", phase: "parse-only", targetCertified: false,
      errors: ["Swift syntax parse exceeded the 20-second budget"] };
  }
  if (result.error) {
    return { status: "UNAVAILABLE", compiler: "swiftc", phase: "parse-only", targetCertified: false,
      errors: [result.error.message] };
  }
  return {
    status: result.status === 0 ? "PARSED_SYNTAX_ONLY" : "SYNTAX_ERROR",
    compiler: "swiftc",
    phase: "parse-only",
    targetCertified: false,
    errors: result.status === 0 ? [] : [String(result.stderr || result.stdout || "Swift parser rejected the source").slice(0, 4000)],
  };
}

/** @param {string} source @param {string} [requestedLanguage] @param {{ syntaxCheck?: boolean }} [options] */
export function auditAppleUISource(source, requestedLanguage = "auto", options = {}) {
  if (typeof source !== "string") throw new TypeError("source must be a string");
  if (Buffer.byteLength(source, "utf8") > MAX_SOURCE_BYTES) throw new RangeError("source exceeds the 1 MB static-hint limit");
  if (!new Set(["auto", "swiftui", "uikit-swift", "objective-c"]).has(requestedLanguage)) {
    throw new RangeError("language must be auto, swiftui, uikit-swift, or objective-c");
  }

  const uncommented = stripComments(source);
  const code = maskStrings(uncommented);
  const scopes = swiftScopeHints(code);
  const language = detectLanguage(code, requestedLanguage);
  if (!options || typeof options !== "object" || Array.isArray(options) ||
      (options.syntaxCheck !== undefined && typeof options.syntaxCheck !== "boolean")) {
    throw new TypeError("options.syntaxCheck must be a boolean when provided");
  }
  const syntaxValidation = options.syntaxCheck && language !== "objective-c"
    ? validateSwiftSyntax(source)
    : null;
  const findings = [];
  const findingKeys = new Set();
  const add = (id, severity, message, index = 0) => {
    const key = `${id}:${lineNumber(source, index)}`;
    if (findingKeys.has(key)) return;
    findingKeys.add(key);
    findings.push({ id, severity, line: lineNumber(source, index), classification: ANALYZER_CLASSIFICATION, message });
  };

  const indexIdentity = /ForEach\s*\([\s\S]{0,220}?(?:\.indices|Array\s*\([^)]*\.enumerated\s*\(\s*\)\s*\))[\s\S]{0,140}?id\s*:\s*\\\.(?:self|offset)/m.exec(code);
  if (indexIdentity) add("mutable-index-identity", "high", "Mutable content appears keyed by index or enumerated offset identity.", indexIdentity.index);

  for (const body of renderBodyRanges(code)) {
    const bodyUuid = /\bUUID\s*\(\s*\)/.exec(body.text);
    if (bodyUuid) {
      add("unstable-uuid-in-render", "high", "UUID() is generated while rendering body, producing unstable identity.", body.start + bodyUuid.index);
      break;
    }
  }

  // Ownership analysis must be Observation-aware. Under the Observation
  // framework, `@State private var model = FeedModel()` is the correct pattern
  // for an `@Observable` type, so flagging it unconditionally — as earlier
  // versions did — pushes authors back toward the superseded @StateObject.
  const observableTypes = new Set();
  for (const match of code.matchAll(/@Observable\b[\s\S]{0,200}?\b(?:final\s+)?class\s+([A-Za-z_]\w*)/gu)) {
    observableTypes.add(match[1]);
  }
  const observableObjectTypes = new Set();
  for (const match of code.matchAll(/\b(?:final\s+)?class\s+([A-Za-z_]\w*)\s*:\s*[^{\n]*\bObservableObject\b/gu)) {
    observableObjectTypes.add(match[1]);
  }
  for (const match of code.matchAll(/@State\b[^\n=]*=\s*([A-Z][A-Za-z0-9_]*)\s*\(/gu)) {
    const typeName = match[1];
    if (observableTypes.has(typeName)) continue;
    if (observableObjectTypes.has(typeName)) {
      add(
        "observableobject-owned-by-state",
        "high",
        `@State owns ObservableObject ${typeName}; an ObservableObject reference must be owned by @StateObject, or the type migrated to @Observable.`,
        match.index,
      );
      continue;
    }
    if (/(?:Store|Manager|Service|ViewModel|Controller|Repository|Client)$/u.test(typeName)) {
      add(
        "state-reference-ownership",
        "medium",
        `@State constructs ${typeName}, whose declaration is not in this source; confirm it is @Observable rather than an ObservableObject requiring @StateObject.`,
        match.index,
      );
    }
  }
  for (const match of code.matchAll(/@StateObject\b[^\n=]*=\s*([A-Z][A-Za-z0-9_]*)\s*\(/gu)) {
    if (!observableTypes.has(match[1])) continue;
    add(
      "observable-paired-with-stateobject",
      "high",
      `@StateObject owns @Observable type ${match[1]}; an @Observable reference is owned with @State.`,
      match.index,
    );
  }
  for (const match of code.matchAll(/@ObservedObject\b[^\n:=]*:\s*([A-Z][A-Za-z0-9_]*)/gu)) {
    if (!observableTypes.has(match[1])) continue;
    add(
      "observable-paired-with-observedobject",
      "high",
      `@ObservedObject is applied to @Observable type ${match[1]}; pass it as a plain property or @Bindable instead.`,
      match.index,
    );
  }

  const legacyNavigation = /\bNavigationView\s*(?:\{|\()/u.exec(code);
  if (legacyNavigation) {
    add(
      "legacy-navigation-view",
      "high",
      "NavigationView is superseded; use NavigationStack for a single column or NavigationSplitView for multi-column layouts so routing, deep links, and restoration stay value-driven.",
      legacyNavigation.index,
    );
  }

  if (/\.scrollTargetBehavior\s*\(/u.test(code) && !/\.scrollTargetLayout\s*\(/u.test(code)) {
    const scrollTarget = /\.scrollTargetBehavior\s*\(/u.exec(code);
    add(
      "scroll-target-behavior-without-layout",
      "high",
      "scrollTargetBehavior has no scrollTargetLayout to align against, so scroll snapping has no declared targets.",
      scrollTarget.index,
    );
  }

  const legacyOnChange = /\.onChange\s*\(\s*of\s*:[^)]{0,160}\)\s*\{\s*(?:\(\s*)?[A-Za-z_]\w*\s*(?:\)\s*)?in\b/u.exec(code);
  if (legacyOnChange) {
    add(
      "deprecated-onchange-signature",
      "medium",
      "The single-parameter onChange closure is deprecated; take the zero-parameter or (oldValue, newValue) form so the previous value is explicit.",
      legacyOnChange.index,
    );
  }

  const unsafeIsolation = /\bnonisolated\s*\(\s*unsafe\s*\)/u.exec(code);
  if (unsafeIsolation) {
    add(
      "nonisolated-unsafe-escape",
      "high",
      "nonisolated(unsafe) disables data-race checking at this declaration; prove the synchronization or move the state behind an actor or the main actor.",
      unsafeIsolation.index,
    );
  }

  const declarations = new Map();
  for (const match of code.matchAll(/\b(?:struct|class|enum|actor|protocol)\s+([A-Za-z_]\w*)\b/g)) {
    if (declarations.has(match[1])) add("duplicate-declaration", "high", `Duplicate declaration named ${match[1]}.`, match.index);
    else declarations.set(match[1], match.index);
  }

  const animationCalls = [...code.matchAll(/\.animation\s*\(/g)];
  const broadAnimation = animationCalls.find((match) => !callContainsValueArgument(code, match.index));
  if (broadAnimation) add("broad-animation", "high", "Animation is not scoped to an explicit value.", broadAnimation.index);

  const motionOccurrences = meaningfulMotionOccurrences(code);
  const repeatingMotion = findRepeatingMotion(code);
  const infiniteAnimation = findObviouslyInfiniteMotion(code);
  if (infiniteAnimation) {
    add(
      "decorative-infinite-animation",
      "high",
      "Indefinitely repeating motion requires product justification, lifecycle control, and a finite/static alternative.",
      infiniteAnimation.index,
    );
  }
  if (repeatingMotion && !hasPairedRepeatingMotionStop(code, repeatingMotion)) {
    add(
      "repeating-motion-lifecycle-missing",
      "high",
      "Repeat, autoreverse, or display-link motion has no visible lifecycle boundary paired with stop, cancellation, or invalidation.",
      repeatingMotion.index,
    );
  }
  const motionWithoutReducePath = motionOccurrences.find((occurrence) => !scopes.motionIsGuarded(occurrence.index) && !hasSemanticReduceMotionPath(code, occurrence));
  if (motionWithoutReducePath) {
    add(
      "reduce-motion-missing",
      "high",
      "Meaningful motion API usage has no explicit Reduce Motion path; preserve equivalent state and feedback with gentler or non-spatial treatment.",
      motionWithoutReducePath.index,
    );
  }

  for (const duration of explicitDurationMatches(code, motionOccurrences).filter((match) => match.value > 0.3)) {
    add(
      "long-ui-animation-duration",
      "medium",
      `Explicit UI animation duration ${duration.text}s exceeds 0.3s; verify a source-backed modal, explanatory, or other deliberate exception.`,
      duration.index,
    );
  }
  const easeIn = /(?:\.easeIn|\.curveEaseIn|CAMediaTimingFunctionName\s*\.\s*easeIn|kCAMediaTimingFunctionEaseIn)\b/.exec(code);
  if (easeIn) add("ease-in-ui-animation", "high", "Ease-in delays visible UI response; verify a rare justified exception or prefer responsive ease-out/ease-in-out motion.", easeIn.index);

  const scaleZero = findScaleZeroNearMotion(code, motionOccurrences);
  if (scaleZero) add("scale-zero-animation", "high", "Animated scale reaches zero, creating a comes-from-nowhere discontinuity; use a subtle nonzero scale with opacity when appropriate.", scaleZero.index);

  const animatedLayout = findAnimatedLayoutMutation(code);
  if (animatedLayout) {
    add(
      "animated-layout-mutation",
      "medium",
      "Frame, bounds, constraint, or layout mutation appears animation-driven; require measured performance and prefer transform/opacity when behavior permits.",
      animatedLayout.index,
    );
  }

  const detached = /\bTask\s*\.\s*detached\b/.exec(code);
  if (detached) add("detached-task", "high", "Task.detached can escape actor, lifecycle, and cancellation ownership.", detached.index);
  for (const match of code.matchAll(/\bTask\s*(?:\{\s*@[^}]+\s+in\s*)?\{/g)) {
    const lineStart = code.lastIndexOf("\n", match.index) + 1;
    const prefix = code.slice(lineStart, match.index);
    if (!/=\s*$|return\s*$/.test(prefix)) {
      add("unstructured-task", "medium", "Task is launched without a visible retained owner.", match.index);
      break;
    }
  }
  const hasAsyncWork = /\bTask\b|\.task\s*\(/.test(code);
  if (hasAsyncWork && !/CancellationError|Task\.isCancelled|withTaskCancellationHandler|\.cancel\s*\(|onDisappear\b|viewDidDisappear\b/.test(code)) {
    add("cancellation-missing", "high", "Asynchronous work has no visible cancellation or lifecycle-stop path.", code.search(/\bTask\b|\.task\s*\(/));
  }

  const blocking = blockingCall(code);
  if (blocking) add("main-thread-blocking", "high", "Potential synchronous I/O, sleep, or wait appears in reachable UI source.", blocking.index);
  const forceOperation = /\b(?:try|as)\s*!|\b[A-Za-z_]\w*!\s*[.[]/.exec(code);
  if (forceOperation) add("unsafe-force-operation", "high", "Reachable UI source contains a force try, cast, or unwrap.", forceOperation.index);

  const hardcoded = findHardcodedString(uncommented);
  if (hardcoded) add("hardcoded-user-facing-string", "medium", "A user-facing string literal is not visibly routed through localization.", hardcoded.index);
  const direction = /\b(?:leftAnchor|rightAnchor|NSLayoutAttributeLeft|NSLayoutAttributeRight)\b|\.(?:multilineTextAlignment|frame)\s*\([^\n]*(?:\.left|\.right)\b|\.padding\s*\(\s*\.(?:left|right)\b/.exec(code);
  if (direction) add("physical-direction-layout", "high", "Physical left/right layout can break RTL; use logical leading/trailing semantics.", direction.index);

  for (const index of scopes.missingNames) {
    add("accessibility-name-missing", "high", "Image-only control needs its own accessible name.", index);
  }
  if (/\bUIButton\b/u.test(code)) {
    for (const match of code.matchAll(/\b([A-Za-z_]\w*)\s*(?:\.\s*setImage\s*\(|\s+setImage\s*:)/gu)) {
      const owner = escapedPattern(match[1]);
      const block = localMotionWindow(code,match.index,1200);
      const declared = new RegExp("\\b"+owner+"\\s*(?::\\s*UIButton\\b|=\\s*UIButton\\b)|\\bUIButton\\s*\\*\\s*\\)?\\s*"+owner+"\\b","u");
      if (!declared.test(code)) continue;
      const name = new RegExp("\\b"+owner+"\\s*(?:\\.\\s*accessibilityLabel\\s*=|\\s+setAccessibilityLabel\\s*:)","u");
      if (!name.test(block)) add("accessibility-name-missing","high","Image-only UIButton needs its own accessible name.",match.index);
    }
  }
  const gesture = /\.onTapGesture\b|addGestureRecognizer\s*(?:\(|:)/.exec(code);
  if (gesture) {
    const local = code.slice(Math.max(0, gesture.index - 220), gesture.index + 260);
    if (!/accessibilityAction|accessibilityTraits|UIAccessibility/.test(local)) {
      add("gesture-only-essential-action", "high", "An essential action appears gesture-only without a semantic or accessibility equivalent.", gesture.index);
    }
  }

  const newApi = DEPLOYMENT_SENSITIVE_PATTERN.exec(code);
  if (newApi && !/#available\s*\(|@available\s*\(/.test(code)) {
    add("availability-guard-missing", "high", "Deployment-sensitive Apple API appears without an availability guard.", newApi.index);
  }
  const compositionMatches = [...code.matchAll(/\.(?:blur|shadow|mask|compositingGroup|drawingGroup)\s*\(|\.(?:ultraThinMaterial|thinMaterial|regularMaterial|thickMaterial)\b/g)];
  if (compositionMatches.length >= 4) {
    add("excessive-compositing", "medium", "Multiple blur/material/shadow/compositing operations require measured rendering proof.", compositionMatches[3].index);
  }
  const doubleOwnership = /\bUIHostingController\b/.test(code)
    && /\bNavigationStack\b|navigationController\??\.\s*(?:pushViewController|setViewControllers)|\.present\s*\(/.test(code);
  if (doubleOwnership) add("double-ui-ownership", "high", "UIKit and SwiftUI both appear to own presentation or navigation.", code.search(/\bUIHostingController\b/));
  const selectorRisk = /\bNSSelectorFromString\s*\(|performSelector\s*\(|valueForKey\s*\(|setValue\s*\([^\n]*forKey\s*:/.exec(code);
  if (selectorRisk) add("objc-bridge-selector-risk", "high", "String-based Objective-C selector or KVC contract needs explicit bridge/runtime-name verification.", selectorRisk.index);

  return {
    classification: ANALYZER_CLASSIFICATION,
    targetCertified: false,
    scope: "Bounded lexical hints; optional Swift compiler parse-only validation does not typecheck, link, build, or prove native runtime behavior.",
    language,
    ...(syntaxValidation ? { syntaxValidation } : {}),
    findings,
    findingIds: [...new Set(findings.map((finding) => finding.id))],
    requiresStructuredAnalysis: true,
    requiresBuildVerification: true,
    requiresNativeRuntimeVerification: true,
    limitations: [
      "Lexical matching cannot resolve types, macros, availability deployment context, or runtime ownership.",
      "A finding is a review hint, while absence of a finding is not certification evidence.",
    ],
  };
}

export const auditSwiftUISource = (source) => auditAppleUISource(source, "swiftui");
