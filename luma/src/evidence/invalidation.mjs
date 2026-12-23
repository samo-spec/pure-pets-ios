import { REQUIRED_EVIDENCE_KINDS } from "./contract.mjs";
import { hasText, isRecord, isSha256 } from "./primitives.mjs";

export const EVIDENCE_INVALIDATION_RULES = Object.freeze({
  source: Object.freeze([...REQUIRED_EVIDENCE_KINDS]),
  configuration: Object.freeze([...REQUIRED_EVIDENCE_KINDS]),
  motion: Object.freeze(["motion-runtime", "animation-runtime", "performance-profile", "studio-handoff"]),
  localization: Object.freeze(["runtime-state", "accessibility-runtime", "rtl-localization-runtime", "studio-handoff"]),
  identity: Object.freeze([...REQUIRED_EVIDENCE_KINDS]),
});

function malformed(errors, condition, message) {
  if (!condition) errors.push(message);
  return condition;
}

export function invalidateStaleEvidence(input) {
  const errors = [];
  if (!isRecord(input) || !Array.isArray(input.nodes) || !isRecord(input.currentHashes)) {
    return {
      validInput: false,
      changedKinds: [],
      invalidated: [],
      current: [],
      errors: ["invalidation input requires nodes and currentHashes"],
    };
  }
  const changedKinds = Array.isArray(input.changedKinds) ? input.changedKinds : [];
  malformed(errors,
    changedKinds.every((kind) => Object.hasOwn(EVIDENCE_INVALIDATION_RULES, kind))
      && new Set(changedKinds).size === changedKinds.length,
    "changedKinds contains an unsupported or duplicate change class");

  const nodes = new Map();
  for (const [index, node] of input.nodes.entries()) {
    if (!isRecord(node)
      || !hasText(node.id, 256)
      || !REQUIRED_EVIDENCE_KINDS.includes(node.kind)
      || !isSha256(node.sha256)
      || !Array.isArray(node.dependencies)) {
      errors.push(`node ${index} requires id, supported kind, SHA-256, and dependencies`);
      continue;
    }
    if (nodes.has(node.id)) {
      errors.push(`duplicate invalidation node: ${node.id}`);
      continue;
    }
    const dependencyIds = new Set();
    let dependenciesValid = true;
    for (const [dependencyIndex, dependency] of node.dependencies.entries()) {
      if (!isRecord(dependency)
        || !hasText(dependency.id, 256)
        || !isSha256(dependency.sha256)
        || dependencyIds.has(dependency.id)) {
        errors.push(`node ${node.id} dependency ${dependencyIndex} requires a unique ID and SHA-256`);
        dependenciesValid = false;
      } else {
        dependencyIds.add(dependency.id);
      }
    }
    if (dependenciesValid) nodes.set(node.id, { ...node, dependencies: node.dependencies.map((item) => ({ ...item })) });
  }

  for (const [id, hash] of Object.entries(input.currentHashes)) {
    if (!hasText(id, 256) || !isSha256(hash)) errors.push(`currentHashes.${id} must be SHA-256`);
  }
  for (const node of nodes.values()) {
    for (const dependency of node.dependencies) {
      if (!nodes.has(dependency.id)) errors.push(`node ${node.id} references unknown dependency ${dependency.id}`);
      if (dependency.id === node.id) errors.push(`node ${node.id} cannot depend on itself`);
      if (nodes.has(dependency.id) && dependency.sha256 !== nodes.get(dependency.id).sha256) {
        errors.push(`node ${node.id} dependency ${dependency.id} does not bind the dependency node's recorded SHA-256`);
      }
    }
  }

  const visiting = new Set();
  const visited = new Set();
  const cycles = new Set();
  function visit(id, trail) {
    if (visiting.has(id)) {
      const start = trail.indexOf(id);
      for (const cycleId of trail.slice(start)) cycles.add(cycleId);
      return;
    }
    if (visited.has(id) || !nodes.has(id)) return;
    visiting.add(id);
    for (const dependency of nodes.get(id).dependencies) visit(dependency.id, [...trail, id]);
    visiting.delete(id);
    visited.add(id);
  }
  for (const id of nodes.keys()) visit(id, []);
  if (cycles.size > 0) errors.push(`evidence dependency cycle: ${[...cycles].sort().join(", ")}`);

  const reasons = new Map();
  function invalidate(id, reason) {
    const list = reasons.get(id) || [];
    if (!list.includes(reason)) list.push(reason);
    reasons.set(id, list);
  }
  const supportedChangedKinds = changedKinds.filter((kind) => Object.hasOwn(EVIDENCE_INVALIDATION_RULES, kind));
  const changedEvidenceKinds = new Set(supportedChangedKinds.flatMap((kind) => EVIDENCE_INVALIDATION_RULES[kind]));
  for (const node of nodes.values()) {
    if (cycles.has(node.id)) invalidate(node.id, "dependency-cycle");
    if (changedEvidenceKinds.has(node.kind)) {
      invalidate(node.id, `changed-class:${supportedChangedKinds
        .filter((kind) => EVIDENCE_INVALIDATION_RULES[kind].includes(node.kind))
        .join("+")}`);
    }
    const currentHash = input.currentHashes[node.id];
    if (!isSha256(currentHash)) invalidate(node.id, "current-hash-missing");
    else if (currentHash !== node.sha256) invalidate(node.id, "artifact-hash-changed");
    for (const dependency of node.dependencies) {
      const currentDependencyHash = input.currentHashes[dependency.id];
      if (!isSha256(currentDependencyHash)) invalidate(node.id, `dependency-hash-missing:${dependency.id}`);
      else if (currentDependencyHash !== dependency.sha256) invalidate(node.id, `dependency-hash-changed:${dependency.id}`);
    }
  }

  let propagated = true;
  while (propagated) {
    propagated = false;
    for (const node of nodes.values()) {
      for (const dependency of node.dependencies) {
        if (reasons.has(dependency.id) && !reasons.has(node.id)) {
          invalidate(node.id, `dependency-invalidated:${dependency.id}`);
          propagated = true;
        }
      }
    }
  }

  const invalidated = [...reasons.entries()]
    .map(([id, nodeReasons]) => ({ id, kind: nodes.get(id)?.kind ?? null, reasons: nodeReasons.sort() }))
    .sort((left, right) => left.id.localeCompare(right.id, "en"));
  const invalidatedIds = new Set(invalidated.map((item) => item.id));
  const current = [...nodes.values()]
    .filter((node) => !invalidatedIds.has(node.id))
    .map((node) => ({ id: node.id, kind: node.kind }))
    .sort((left, right) => left.id.localeCompare(right.id, "en"));
  return {
    validInput: errors.length === 0,
    changedKinds: [...changedKinds],
    invalidated,
    current,
    errors,
  };
}
