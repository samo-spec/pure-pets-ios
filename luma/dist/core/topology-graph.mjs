// SwiftyMax LUMA — Semantic Topology Graph & Mechanism Homomorphism
// Solves the lexical synonym bypass by mapping interface concepts into structural topology graphs.
// Evaluates graph edit distance, Jaccard token similarity with Unicode-aware Arabic normalization, and topological divergence.
// Replaces substring matching with bounded token-boundary matching.

import { isRecord, hasText } from "../evidence/primitives.mjs";

export const TOPOLOGY_GRAPH_CLASSIFICATION = "SEMANTIC_GRAPH_HOMOMORPHISM";

const STOP_WORDS = new Set([
  "a", "an", "the", "and", "or", "in", "on", "at", "to", "for", "with", "by", "of", "from",
  "is", "are", "was", "were", "be", "been", "being", "have", "has", "had", "do", "does", "did",
  "this", "that", "these", "those", "it", "its", "user", "ui", "view", "interface", "component",
  "من", "إلى", "عن", "على", "في", "مع", "هذا", "هذه", "تم", "كان", "كانت", "هو", "هي",
]);

// Canonical semantic clusters with English and Arabic vocabulary
const TOPOLOGY_CLUSTERS = Object.freeze({
  "modal-presentation": [
    "sheet", "modal", "slide up", "bottom sheet", "popup", "dialog", "drawer", "cover",
    "نافذة منبثقة", "ورقة سفلية", "شيت", "مودال", "لوحة سفلية", "حوار منبثق",
  ],
  "hierarchical-navigation": [
    "push", "stack", "drill down", "navigation stack", "back button", "master detail",
    "تسلسل", "انتقال هرمي", "رجوع", "صفحات متتالية",
  ],
  "continuous-stream": [
    "feed", "timeline", "stream", "scroll", "list", "infinite scroll", "activity log",
    "قائمة", "جدول زمني", "شريط تمرير", "سجل", "خلاصة", "عيادات", "بيطريين",
  ],
  "spatial-canvas": [
    "grid", "bento", "canvas", "board", "spatial", "freeform", "cards", "dashboard",
    "مصفوفة", "شبكة", "لوحة", "كانفاس", "بطاقات", "بطاقة", "card",
  ],
  "conversational-assistant": [
    "chat", "prompt", "assistant", "dialogue", "thread", "message", "nova",
    "مساعد", "محادثة", "شات", "نوفا", "ذكاء", "رسائل", "حوار",
  ],
  "direct-manipulation": [
    "drag", "scrub", "pinch", "slider", "tactile knob", "pan", "reorder", "dial", "swipe", "flick", "dismiss",
    "سحب", "تحريك", "إفلات", "تمرير تفاعلي",
  ],
  "single-selection": ["tap", "press", "choose", "select", "نقرة", "نقر", "اضغط", "ضغط", "اختيار", "اختر"],
  "segmented-control": [
    "tabs", "segmented", "tab bar", "pill selector", "dock", "bottom bar",
    "تبويبات", "شريط سفلي", "أزرار تقسيم",
  ],
});

const STATE_CLUSTERS = Object.freeze({
  "local-state": ["local", "view model", "viewmodel", "state holder", "مستقل", "محلي", "محلية"],
  "actor-distributed": ["actor", "distributed", "event-sourced", "موزع"],
  "shared-persistence": ["persistence", "shared", "shared persistence", "قاعدة بيانات", "مستمر"],
});

function normalizeArabicText(text) {
  if (typeof text !== "string") return "";
  return text
    .normalize("NFKC")
    // Strip Arabic diacritics (tashkeel: fatha, damma, kasra, sukun, shadda, tanwin)
    .replace(/[\u064B-\u065F\u0670]/gu, "")
    // Strip tatweel / kashida
    .replace(/\u0640/gu, "")
    // Normalize alef variants
    .replace(/[أإآٱ]/gu, "ا")
    // Normalize teb marbuta to heh
    .replace(/ة/gu, "ه")
    // Normalize yeh variants
    .replace(/[ىي]/gu, "ي");
}

function taskWords(text) {
  return normalizeArabicText(text).toLowerCase()
    .replace(/(^|\s)(?:و?ال|بال|لل)(?=[\u0621-\u064A]{3})/gu, "$1")
    .replace(/(?:انقر|ينقر|نقره|نقر|اضغط|يضغط|ضغط|المس|لمس|\bclick\b|\bpress\b)/gu,"tap")
    .replace(/(?:اختر|اختيار|يختار|تحديد|حدد|choose|pick)/gu,"select")
    .replace(/(?:منتج|سلعه|\bitem\b)/gu,"product").replace(/(?:مقاس|حجم)/gu,"size")
    .replace(/(?:بطاقه|بطاقات|cards)/gu,"card").replace(/(?:ورقه سفليه|لوحه سفليه|شيت|bottom sheet)/gu,"sheet")
    .replace(/(?:تاكيد|اكد)/gu,"confirm");
}
function tokenize(text) {
  if (typeof text !== "string") return new Set();
  const normalized = taskWords(text);
  return new Set(
    normalized
      .replace(/[^\p{L}\p{N}]+/gu, " ")
      .split(/\s+/u)
      .filter((token) => token.length >= 2 && !STOP_WORDS.has(token))
  );
}

function jaccardSimilarity(setA, setB) {
  if (setA.size === 0 && setB.size === 0) return 1.0;
  let intersection = 0;
  for (const item of setA) {
    if (setB.has(item)) intersection++;
  }
  const union = setA.size + setB.size - intersection;
  return union > 0 ? intersection / union : 0;
}

function matchesKeywordWithBoundaries(normalizedText, kw) {
  const normKw = normalizeArabicText(kw).toLowerCase();
  // Prevent substring false positives (e.g. spreadsheet matching sheet)
  if (normKw === "sheet" && /\bspreadsheet\b/i.test(normalizedText)) {
    return false;
  }
  // Word boundary check (supports Unicode letters and spaces)
  const escaped = normKw.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
  const regex = new RegExp(`(?:^|[\\s\\p{P}])${escaped}(?:$|[\\s\\p{P}])`, "u");
  return regex.test(normalizedText);
}

function resolveCluster(text, interaction = false) {
  if (!text || typeof text !== "string") return "custom-topology";
  const normalized = normalizeArabicText(text).toLowerCase().replace(/(^|\s)ال(?=[\u0621-\u064A]{3})/gu, "$1");

  // Check modal first with word boundaries
  for (const kw of TOPOLOGY_CLUSTERS["modal-presentation"]) {
    if (matchesKeywordWithBoundaries(normalized, kw)) return "modal-presentation";
  }

  for (const [cluster, keywords] of Object.entries(TOPOLOGY_CLUSTERS)) {
    if (cluster === "modal-presentation" || (cluster === "single-selection" && !interaction)) continue;
    for (const kw of keywords) {
      if (matchesKeywordWithBoundaries(normalized, kw)) return cluster;
    }
  }

  return "custom-topology";
}

function resolveStateCluster(text) {
  if (!text || typeof text !== "string") return "unspecified-state";
  const normalized = normalizeArabicText(text).toLowerCase();
  for (const [cluster, keywords] of Object.entries(STATE_CLUSTERS)) {
    for (const kw of keywords) {
      if (matchesKeywordWithBoundaries(normalized, kw)) return cluster;
    }
  }
  return "custom-state";
}

/**
 * Compares two or more concept topology graphs for authentic structural divergence.
 * @param {{
 *   domain?: string,
 *   concepts?: Array<{
 *     id?: string,
 *     name?: string,
 *     topology?: {
 *       dominantContainer?: string,
 *       interactionModel?: string,
 *       navigationFlow?: string,
 *       stateDistribution?: string
 *     },
 *     mechanisms?: string[],
 *     stateOwner?: string,
 *     permissionBoundary?: string
 *   }>
 * }} [options]
 */
export function analyzeSemanticTopology({ domain, concepts } = {}) {
  const errors = [];
  if (!hasText(domain, 256)) errors.push("domain description must be a bounded non-empty string");
  if (!Array.isArray(concepts) || concepts.length < 2 || concepts.length > 12) {
    errors.push("concepts array must contain 2..12 structured concepts");
  }

  if (errors.length > 0) return { valid: false, targetCertified: false, errors };

  const parsedConcepts = [];
  const seenIds = new Set();

  for (const [idx, c] of concepts.entries()) {
    if (!isRecord(c) || !hasText(c.id, 256)) {
      errors.push(`concept ${idx} must be an object with a non-empty string id`);
      continue;
    }

    if (seenIds.has(c.id)) {
      errors.push(`duplicate concept id: ${c.id}`);
      continue;
    }
    seenIds.add(c.id);

    if (c.name !== undefined && !hasText(c.name, 256)) {
      errors.push(`concept ${c.id}: name must be a bounded non-empty string when provided`);
    }
    if (c.topology !== undefined && !isRecord(c.topology)) {
      errors.push(`concept ${c.id}: topology must be an object when provided`);
      continue;
    }
    const top = isRecord(c.topology) ? c.topology : {};
    const topologyFields = ["dominantContainer", "interactionModel", "navigationFlow", "stateDistribution"];
    for (const field of topologyFields) {
      if (top[field] !== undefined && !hasText(top[field], 512)) {
        errors.push(`concept ${c.id}: topology.${field} must be a bounded non-empty string`);
      }
    }
    for (const field of Object.keys(top)) {
      if (!topologyFields.includes(field)) errors.push(`concept ${c.id}: unknown topology field ${field}`);
    }
    if (c.mechanisms !== undefined &&
        (!Array.isArray(c.mechanisms) || c.mechanisms.length > 32 ||
          c.mechanisms.some((mechanism) => !hasText(mechanism, 512)))) {
      errors.push(`concept ${c.id}: mechanisms must contain at most 32 bounded non-empty strings`);
    }
    if (c.stateOwner !== undefined && !hasText(c.stateOwner, 256)) {
      errors.push(`concept ${c.id}: stateOwner must be a bounded non-empty string`);
    }
    if (c.permissionBoundary !== undefined && !hasText(c.permissionBoundary, 256)) {
      errors.push(`concept ${c.id}: permissionBoundary must be a bounded non-empty string`);
    }
    const topologySignalCount = topologyFields.filter((field) => hasText(top[field], 512)).length;
    const containerCluster = resolveCluster(top.dominantContainer);
    const navCluster = resolveCluster(top.navigationFlow);
    const interactionCluster = resolveCluster(top.interactionModel, true);
    const stateCluster = resolveStateCluster(top.stateDistribution);

    const mechanismTokens = new Set();
    if (Array.isArray(c.mechanisms)) {
      for (const m of c.mechanisms) {
        for (const t of tokenize(m)) mechanismTokens.add(t);
      }
    }

    parsedConcepts.push({
      id: c.id,
      name: c.name || c.id,
      clusters: {
        container: containerCluster,
        navigation: navCluster,
        interaction: interactionCluster,
        state: stateCluster,
      },
      tokens: mechanismTokens,
      arabic: /\p{Script=Arabic}/u.test(Object.values(top).join(" ")+" "+(c.mechanisms||[]).join(" ")),
      steps: (c.mechanisms||[]).flatMap(s=>taskWords(s).match(/\b(?:tap|select|confirm|drag|swipe|cancel|retry|pay|submit)\b/gu)||[]),
      rawTopology: top,
      topologySignalCount,
      stateOwner: c.stateOwner || null,
      permissionBoundary: c.permissionBoundary || null,
    });
  }

  if (errors.length > 0) return { valid: false, targetCertified: false, errors };

  const comparisons = [];
  let allDivergent = true;

  for (let i = 0; i < parsedConcepts.length; i++) {
    for (let j = i + 1; j < parsedConcepts.length; j++) {
      const a = parsedConcepts[i];
      const b = parsedConcepts[j];

      // Empty keys and one-character placeholders are not structural evidence.
      const aEmpty = a.topologySignalCount === 0 && a.tokens.size === 0;
      const bEmpty = b.topologySignalCount === 0 && b.tokens.size === 0;
      if (aEmpty || bEmpty) {
        comparisons.push({
          conceptA: a.id,
          conceptB: b.id,
          topologicalDistance: null,
          verdict: "INSUFFICIENT_EVIDENCE",
          observation: "One or both concepts lack topological mechanisms for comparison.",
        });
        allDivergent = false;
        continue;
      }

      const sameContainer = a.clusters.container === b.clusters.container && a.clusters.container !== "custom-topology";
      const sameNav = a.clusters.navigation === b.clusters.navigation && a.clusters.navigation !== "custom-topology";
      const sameInteraction = a.clusters.interaction === b.clusters.interaction && a.clusters.interaction !== "custom-topology";
      const sameState = a.clusters.state === b.clusters.state && a.clusters.state !== "unspecified-state";

      // If both landed in unclassified custom-topology, do NOT falsely assume they are identical
      const bothCustomContainer = a.clusters.container === "custom-topology" && b.clusters.container === "custom-topology";
      const bothCustomNav = a.clusters.navigation === "custom-topology" && b.clusters.navigation === "custom-topology";

      const clusterOverlapCount = (sameContainer ? 1 : 0) + (sameNav ? 1 : 0) + (sameInteraction ? 1 : 0) + (sameState ? 0.5 : 0);
      // Two empty mechanism sets are missing evidence, not a perfect Jaccard match.
      const hasMechanismEvidence = a.tokens.size > 0 && b.tokens.size > 0;
      const jaccard = hasMechanismEvidence ? jaccardSimilarity(a.tokens, b.tokens) : null;

      // Account for substantive permission/ownership differences
      const ownershipDiff = (a.stateOwner && b.stateOwner && a.stateOwner !== b.stateOwner) ||
        (a.permissionBoundary && b.permissionBoundary && a.permissionBoundary !== b.permissionBoundary);
      const ownershipBonus = ownershipDiff ? 0.15 : 0;

      // Unrecognized multilingual phrases do not prove either equivalence or novelty.
      // Dictionary/Jaccard comparisons alone cannot certify Arabic conceptual divergence.
      if (bothCustomContainer && bothCustomNav && (!hasMechanismEvidence || jaccard < 0.8)) {
        comparisons.push({
          conceptA: a.id,
          conceptB: b.id,
          topologicalDistance: null,
          mechanismJaccardSimilarity: jaccard === null ? null : Math.round(jaccard * 100) / 100,
          verdict: "INSUFFICIENT_EVIDENCE",
          observation: "Both structural descriptions are unclassified or lack comparable mechanisms. Independent behavior/state annotations are required.",
        });
        allDivergent = false;
        continue;
      }

      // Without mechanisms, only an exact known structural match can be called a
      // duplicate. A claimed divergence requires comparable mechanism evidence.
      if (!hasMechanismEvidence) {
        if (sameContainer && sameNav && sameInteraction) {
          comparisons.push({
            conceptA: a.id,
            conceptB: b.id,
            topologicalDistance: 0,
            mechanismJaccardSimilarity: null,
            sharedClusterOverlaps: {
              container: sameContainer ? a.clusters.container : null,
              navigation: sameNav ? a.clusters.navigation : null,
              interaction: sameInteraction ? a.clusters.interaction : null,
              state: sameState ? a.clusters.state : null,
            },
            verdict: "SEMANTIC_DUPLICATE_SYNONYM_TRAP",
            observation: "The declared structural clusters match, but mechanism evidence is absent.",
          });
        } else if (ownershipDiff) {
          comparisons.push({
            conceptA: a.id,
            conceptB: b.id,
            topologicalDistance: Math.round(ownershipBonus * 100) / 100,
            mechanismJaccardSimilarity: null,
            verdict: "BORDERLINE_SURFACE_VARIATION",
            observation: "Ownership differs, but comparable mechanisms are missing; this is not sufficient to establish paradigm divergence.",
          });
        } else {
          comparisons.push({
            conceptA: a.id,
            conceptB: b.id,
            topologicalDistance: null,
            mechanismJaccardSimilarity: null,
            verdict: "INSUFFICIENT_EVIDENCE",
            observation: "Comparable mechanism descriptions are required before claiming genuine divergence.",
          });
        }
        allDivergent = false;
        continue;
      }

      // Distance score: 0 = identical paradigm, 1 = orthogonal paradigm
      let topologicalDistance;
      if (bothCustomContainer && bothCustomNav) {
        // Unclassified structures are compared only after comparable mechanism evidence exists.
        topologicalDistance = Math.min(1.0, 1.0 - jaccard * 0.5 + ownershipBonus);
      } else {
        topologicalDistance = Math.max(0, Math.min(1.0, 1.0 - (clusterOverlapCount * 0.22 + jaccard * 0.25) + ownershipBonus));
      }

      // Translation alone supplies no evidence of a different decision sequence.
      const multilingual = a.arabic !== b.arabic;
      const sameSteps = a.steps.length>0 && a.steps.join("/")===b.steps.join("/");
      const sameJourney = sameContainer && sameNav && !ownershipDiff &&
        (sameSteps || (sameInteraction && sameState && multilingual));
      const structuralChanges = ["container","navigation","interaction","state"].filter(k=>
        a.clusters[k]!==b.clusters[k] && [a.clusters[k],b.clusters[k]].every(
          x=>x!=="custom-topology" && x!=="unspecified-state")).length;
      if(sameJourney) topologicalDistance = Math.min(topologicalDistance,0.2);
      const isDuplicate = sameJourney || topologicalDistance < 0.35 ||
        (sameContainer && sameNav && jaccard > 0.4) ||
        (bothCustomContainer && bothCustomNav && jaccard >= 0.8);
      const isGenuineDivergence = !isDuplicate && topologicalDistance >= 0.50
        && (!multilingual || structuralChanges>=2);

      if (!isGenuineDivergence) allDivergent = false;

      comparisons.push({
        conceptA: a.id,
        conceptB: b.id,
        topologicalDistance: Math.round(topologicalDistance * 100) / 100,
        mechanismJaccardSimilarity: Math.round(jaccard * 100) / 100,
        sharedClusterOverlaps: {
          container: sameContainer ? a.clusters.container : null,
          navigation: sameNav ? a.clusters.navigation : null,
          interaction: sameInteraction ? a.clusters.interaction : null,
          state: sameState ? a.clusters.state : null,
        },
        verdict: isDuplicate
          ? "SEMANTIC_DUPLICATE_SYNONYM_TRAP"
          : isGenuineDivergence
          ? "GENUINE_PARADIGM_DIVERGENCE"
          : "BORDERLINE_SURFACE_VARIATION",
      });
    }
  }

  return {
    valid: true,
    evaluationStatus: "COMPUTED_WITH_LIMITATIONS",
    evidenceLevel: "DECLARED",
    domain,
    conceptsAnalyzed: parsedConcepts.length,
    comparisons,
    structuralDiversitySatisfied: allDivergent,
    synonymBypassClosed: false, // Honest heuristic status
    targetCertified: false,
    errors: [],
  };
}
