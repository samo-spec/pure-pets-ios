// LUMA — bounded, advisory Kotlin/Jetpack Compose source checks.
// Not a Kotlin parser; never use this result as build, runtime, or visual proof.
export const ANDROID_ANALYZER_CLASSIFICATION = "STATIC_HINT";

function withoutComments(source) {
  // Preserve string literals and line numbers while excluding ordinary Kotlin comments.
  return source.replace(/("(?:\\\\.|[^"\\\\])*"|\u0027(?:\\\\.|[^\u0027\\\\])*\u0027)|\/\*[\s\S]*?\*\/|\/\/[^\n]*/g,
    (part, quoted) => quoted || part.replace(/[^\n]/g, " "));
}

/** @param {string} source @param {{ expectedFont?: string }} [options] */
export function auditAndroidComposeSource(source, options = {}) {
  if (typeof source !== "string") throw new TypeError("source must be a string");
  if (source.length > 1_000_000) throw new RangeError("source must not exceed 1 MB");
  if (!options || typeof options !== "object" || Array.isArray(options)) {
    throw new TypeError("options must be an object");
  }
  const expectedFont = options.expectedFont;
  if (expectedFont !== undefined && (typeof expectedFont !== "string" || !expectedFont.trim() || expectedFont.length > 100)) {
    throw new TypeError("expectedFont must be a nonempty bounded verified font-family name");
  }

  const code = withoutComments(source);
  const findings = [];
  const add = (id, severity, message, index) => {
    findings.push({
      id, severity, message, classification: ANDROID_ANALYZER_CLASSIFICATION,
      line: source.slice(0, index).split("\n").length,
    });
  };
  const check = (id, severity, message, expression) => {
    const match = expression.exec(code);
    if (match) add(id, severity, message, match.index);
  };

  // Localization: a Kotlin literal shown directly in a Text composable is suspicious.
  for (const match of code.matchAll(/\bText\s*\(\s*(?:text\s*=\s*)?"([^"\n]{2,})"/g)) {
    const content = match[1];
    if (!/^[a-z][a-z0-9_]*(?:\.[a-z0-9_]+)+$/iu.test(content) && !/^[0-9\s+.,:/%\-]+$/u.test(content)) {
      add("hardcoded-user-facing-string", "high", "Direct visible literal in Text; bind real values/values-ar string resources or prove an exception.", match.index);
    }
  }

  // Lazy lists need stable item identity; positional identity can misbind reused rows after inserts.
  for (const match of code.matchAll(/\bitems(?:Indexed)?\s*\(([^)]{0,512})\)\s*\{/gu)) {
    if (!/\bkey\s*=/u.test(match[1])) {
      add("unstable-lazy-list-identity", "high",
        "LazyColumn/LazyRow items have no declared stable key. Bind identity to an immutable domain ID and verify state restoration.", match.index);
    }
  }

  // Icon-only actions need an accessible name. This bounded source window is a hint,
  // not a Kotlin AST: it deliberately reports uncertain cases for human review.
  let iconButtonIndex = code.indexOf("IconButton");
  while (iconButtonIndex >= 0) {
    const nextIconButton = code.indexOf("IconButton", iconButtonIndex + 10);
    const blockEnd = nextIconButton >= 0 ? nextIconButton : Math.min(code.length, iconButtonIndex + 800);
    const block = code.slice(iconButtonIndex, blockEnd);
    const hasNonNullContentDescription = /\bcontentDescription\s*=\s*(?!null\b)(?:"[^"]+"|[A-Za-z_][A-Za-z0-9_.]*)/u.test(block);
    const hasExplicitSemantics = /\bsemantics\s*\{[\s\S]{0,320}\b(?:contentDescription|onClick|role)\s*(?:=|\()/u.test(block);
    if (!hasNonNullContentDescription && !hasExplicitSemantics) {
      add("icon-button-accessibility-label-review", "high",
        "IconButton has no visible contentDescription/semantics label in its bounded body; verify its TalkBack name.", iconButtonIndex);
    }
    iconButtonIndex = nextIconButton;
  }
  for (const match of code.matchAll(/\bpointerInput\s*\(/gu)) {
    const local = code.slice(Math.max(0, match.index - 220), match.index + 520);
    if (!/\b(?:clickable|combinedClickable)\s*\(/u.test(local) &&
        !/\bsemantics\s*\{[\s\S]{0,240}\b(?:onClick|role|contentDescription)\b/u.test(local)) {
      add("gesture-only-action-review", "high",
        "Custom pointer input has no nearby explicit action semantics. Verify TalkBack role, label, activation and non-gesture alternative.", match.index);
    }
  }

  check("navigation-architecture-review", "high",
    "Navigation Compose detected. Preserve the target's Activity-based navigation unless explicitly authorized to migrate.",
    /\b(?:NavHost|rememberNavController)\s*\(/u);

  check("physical-direction-layout", "medium",
    "Physical left/right or absolute offset may break Arabic RTL. Verify the target and prefer start/end or relative placement.",
    /(?:\.padding\s*\(\s*(?:left|right)\s*=|\.absoluteOffset\s*\(|\bLayoutDirection\s*\.\s*Ltr\b)/u);

  if (expectedFont) {
    check("font-family-substitution-review", "high",
      `An explicit system font may override the verified ${expectedFont} family; use the actual theme typography/PPBrandFont unless there is a documented exception.`,
      /\bfontFamily\s*=\s*FontFamily\s*\.\s*(?:Default|SansSerif|Serif|Monospace|Cursive)\b/u);
  }

  check("font-unit-mismatch", "high",
    "Compose fontSize uses sp, not dp. Compile and validate the actual typography mapping.",
    /\bfontSize\s*=\s*\d+(?:\.\d+)?\s*\.dp\b/u);

  if (/\brememberInfiniteTransition\s*\(/u.test(code)
    && !/\b(?:reduceMotion|isReduceMotionEnabled|MotionDurationScale|durationScale)\b/u.test(code)) {
    const match = /\brememberInfiniteTransition\s*\(/u.exec(code);
    add("infinite-motion-reduced-path-review", "high",
      "Infinite Compose motion has no visible reduced-motion/lifecycle alternative. This is a review hint, not proof of a defect.",
      match.index);
  }

  check("font-scale-overwrite-review", "medium",
    "Manual Density(fontScale = ...) needs large-font, font-scaling and clipping validation on actual devices.",
    /\bDensity\s*\([\s\S]{0,160}?\bfontScale\s*=/u);

  return {
    platform: "android",
    language: "kotlin-compose",
    classification: ANDROID_ANALYZER_CLASSIFICATION,
    certified: false,
    expectedFont: expectedFont ?? null,
    scope: "Bounded Kotlin/Compose static risk hints only; no compilation, accessibility tree, rendering, localization coverage, parity, or native runtime verification.",
    findings,
    findingIds: [...new Set(findings.map((finding) => finding.id))],
    requiresStructuredAnalysis: true,
    requiresBuildVerification: true,
    requiresNativeRuntimeVerification: true,
    limitations: [
      "Regex-based static hints can miss code paths or flag intentionally justified design choices.",
      "Only the live Android source, Gradle tests, native device/runtime and captured renders can verify behavior and visual quality.",
      "Brand font names and token mappings must be established from target project sources before audit.",
    ],
  };
}
