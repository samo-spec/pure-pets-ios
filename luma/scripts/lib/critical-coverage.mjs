// High-risk coverage gates: synthetic package evidence only, never device/UX certification.
export const CRITICAL_MODULE_GATES = Object.freeze({
  "crypto-crucible.mjs": [85, 70, 100],
  "studio-materials.mjs": [90, 75, 100],
  "chroma-harmonizer.mjs": [90, 75, 100],
  "typography.mjs": [90, 80, 100],
  "type-stress.mjs": [85, 70, 100],
  "topology-graph.mjs": [90, 75, 100],
  "spring-physics.mjs": [90, 80, 100],
  "saliency.mjs": [75, 75, 100],
  "tool-registry.mjs": [80, 65, 55],
  "trust.mjs": [80, 60, 100],
  "signing.mjs": [100, 50, 100],
  "host-trust.mjs": [85, 60, 100],
  "benchmark.mjs": [90, 70, 90],
  "execution-intelligence.mjs": [85, 65, 95],
});
export function checkCriticalCoverage(report) {
  const lines = typeof report === "string" ? report.split(/\r?\n/u) : [];
  const failures = [];
  const observed = [];
  for (const [file, thresholds] of Object.entries(CRITICAL_MODULE_GATES)) {
    const escaped = file.replace(/[.*+?^${}()|[\]\\]/gu, "\\$&");
    const name = new RegExp("(?:^|\\s)" + escaped + "\\s*\\|", "u");
    const line = lines.find((entry) => name.test(entry));
    const match = line?.match(/\|\s*([\d.]+)\s*\|\s*([\d.]+)\s*\|\s*([\d.]+)/u);
    if (!match) { failures.push(file + ": missing coverage row"); continue; }
    const percentages = match.slice(1, 4).map(Number);
    observed.push({ module: file, lines: percentages[0], branches: percentages[1], functions: percentages[2] });
    ["lines", "branches", "functions"].forEach((metric, index) => {
      if (!Number.isFinite(percentages[index]) || percentages[index] < thresholds[index]) {
        failures.push(file + ": " + metric + " " + percentages[index] + "% below " + thresholds[index] + "% minimum");
      }
    });
  }
  return { pass: failures.length === 0, status: failures.length === 0 ? "PASSED_PACKAGE_COVERAGE_ONLY" : "FAILED",
    moduleCount: Object.keys(CRITICAL_MODULE_GATES).length, observed, thresholds: CRITICAL_MODULE_GATES, failures };
}
