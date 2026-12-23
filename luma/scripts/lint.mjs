#!/usr/bin/env node
import { readFile } from "node:fs/promises";
import path from "node:path";

import { PACKAGE_ROOT, walkFiles } from "./lib/release-utils.mjs";

/**
 * Dependency-free lint for this package's own JavaScript.
 *
 * The package ships zero runtime and zero development dependencies, which is a
 * deliberate supply-chain property, so ESLint is not installed. CI additionally
 * runs a pinned `npx eslint` and `tsc --noEmit` pass for the checks that need a
 * real parser and type graph; this script covers the repository-specific rules
 * that must hold on every developer machine with nothing installed.
 */

const LINTED_ROOTS = Object.freeze(["src", "scripts", "tests"]);
const MAX_LINE_LENGTH = 200;

const RULES = Object.freeze([
  {
    id: "no-var",
    severity: "error",
    pattern: /(^|[^\w.])var\s+[A-Za-z_$]/u,
    message: "use const or let instead of var",
  },
  {
    id: "no-loose-equality",
    severity: "error",
    pattern: /[^=!<>]==[^=]|[^!]!=[^=]/u,
    message: "use strict equality (=== / !==)",
  },
  {
    id: "no-debugger",
    severity: "error",
    pattern: /\bdebugger\b/u,
    message: "remove the debugger statement",
  },
  {
    id: "no-eval",
    severity: "error",
    pattern: /\beval\s*\(|new\s+Function\s*\(/u,
    message: "dynamic evaluation is forbidden in this package",
  },
  {
    id: "no-sync-child-process",
    severity: "error",
    pattern: /\bexecSync\s*\(/u,
    message: "use spawnSync with an argument array instead of a shell string",
  },
  {
    id: "no-focused-test",
    severity: "error",
    pattern: /\btest\.only\s*\(|\bdescribe\.only\s*\(/u,
    message: "a focused test would silently skip the rest of the suite",
  },
  {
    id: "no-skipped-test",
    severity: "error",
    pattern: /\btest\.skip\s*\(|\bit\.skip\s*\(/u,
    message: "a skipped test hides a real gap; delete it or fix it",
  },
  {
    id: "no-trailing-whitespace",
    severity: "error",
    pattern: /[ \t]+$/u,
    message: "remove trailing whitespace",
  },
  {
    id: "no-tab-indent",
    severity: "error",
    pattern: /^\t/u,
    message: "indent with spaces",
  },
]);

const CONSOLE_ALLOWED_PREFIXES = Object.freeze(["scripts/", "src/cli.mjs"]);

function closingIndex(line, from, quote) {
  for (let index = from; index < line.length; index += 1) {
    if (line[index] === "\\") {
      index += 1;
      continue;
    }
    if (line[index] === quote) return index;
  }
  return -1;
}

function stripStringsAndComments(line, state) {
  let output = "";
  let index = 0;
  while (index < line.length) {
    // Template literals and block comments both span lines, so their state has
    // to survive between calls or the rest of the file is scanned as code.
    if (state.inTemplate) {
      const end = closingIndex(line, index, "`");
      if (end === -1) return output;
      state.inTemplate = false;
      index = end + 1;
      output += " ";
      continue;
    }
    if (state.inBlockComment) {
      const end = line.indexOf("*/", index);
      if (end === -1) return output;
      state.inBlockComment = false;
      index = end + 2;
      continue;
    }
    const character = line[index];
    const next = line[index + 1];
    if (character === "/" && next === "/") return output;
    if (character === "/" && next === "*") {
      state.inBlockComment = true;
      index += 2;
      continue;
    }
    if (character === "`") {
      const end = closingIndex(line, index + 1, "`");
      if (end === -1) {
        state.inTemplate = true;
        return `${output} `;
      }
      index = end + 1;
      output += " ";
      continue;
    }
    if (character === '"' || character === "'") {
      const quote = character;
      index += 1;
      while (index < line.length) {
        if (line[index] === "\\") {
          index += 2;
          continue;
        }
        if (line[index] === quote) break;
        index += 1;
      }
      index += 1;
      output += " ";
      continue;
    }
    // A regular-expression literal would otherwise trip the equality rules.
    if (character === "/" && /[=(,:[!&|?{;]\s*$/u.test(output)) {
      index += 1;
      while (index < line.length) {
        if (line[index] === "\\") {
          index += 2;
          continue;
        }
        if (line[index] === "[") {
          while (index < line.length && line[index] !== "]") index += 1;
        }
        if (line[index] === "/") break;
        index += 1;
      }
      index += 1;
      output += " ";
      continue;
    }
    output += character;
    index += 1;
  }
  return output;
}

function addImportedName(name, lineNumber, importedNames, problems) {
  if (!name || !/^[A-Za-z_$][\w$]*$/u.test(name)) return;
  if (importedNames.has(name)) {
    problems.push({ line: lineNumber, id: "no-duplicate-import", message: `${name} is imported more than once` });
  }
  importedNames.add(name);
}

function collectImportedNames(fragment, lineNumber, importedNames, problems) {
  for (const entry of fragment.replace(/[{}]/gu, "").split(",")) {
    const name = entry.trim().split(/\s+as\s+/u).pop()?.trim();
    addImportedName(name, lineNumber, importedNames, problems);
  }
}

async function lintFile(relative, absolute) {
  const problems = [];
  const text = await readFile(absolute, "utf8");
  if (text.includes("\r")) problems.push({ line: 0, id: "no-crlf", message: "use LF line endings" });
  if (text.length > 0 && !text.endsWith("\n")) {
    problems.push({ line: 0, id: "eof-newline", message: "end the file with a newline" });
  }
  if (text.includes("\n\n\n")) {
    problems.push({ line: 0, id: "no-triple-blank-line", message: "collapse consecutive blank lines" });
  }

  const state = { inBlockComment: false, inTemplate: false };
  const lines = text.split("\n");
  const importedNames = new Set();
  let sawNonImport = false;
  let insideImport = false;

  for (const [index, rawLine] of lines.entries()) {
    const lineNumber = index + 1;
    if (rawLine.length > MAX_LINE_LENGTH) {
      problems.push({
        line: lineNumber,
        id: "max-line-length",
        severity: "warning",
        message: `line exceeds ${MAX_LINE_LENGTH} characters`,
      });
    }
    if (/[ \t]+$/u.test(rawLine)) {
      problems.push({ line: lineNumber, id: "no-trailing-whitespace", message: "remove trailing whitespace" });
    }
    if (/^\t/u.test(rawLine)) {
      problems.push({ line: lineNumber, id: "no-tab-indent", message: "indent with spaces" });
    }

    const code = stripStringsAndComments(rawLine, state);
    if (code.trim().length === 0) continue;

    for (const rule of RULES) {
      if (["no-trailing-whitespace", "no-tab-indent"].includes(rule.id)) continue;
      if (rule.pattern.test(code)) {
        problems.push({ line: lineNumber, id: rule.id, message: rule.message });
      }
    }

    if (/\bconsole\s*\./u.test(code) && !CONSOLE_ALLOWED_PREFIXES.some((prefix) => relative.startsWith(prefix))) {
      problems.push({ line: lineNumber, id: "no-console", message: "library code must not write to the console" });
    }

    if (insideImport) {
      collectImportedNames(code, lineNumber, importedNames, problems);
      if (/\bfrom\b|;\s*$/u.test(code)) insideImport = false;
      continue;
    }
    if (/^\s*import\b/u.test(code)) {
      if (sawNonImport) {
        problems.push({ line: lineNumber, id: "imports-first", message: "place all imports before other statements" });
      }
      // A braced import that does not close on this line continues below.
      if (code.includes("{") && !code.includes("}")) insideImport = true;
      const named = /\{([^}]*)\}/u.exec(code);
      if (named) collectImportedNames(named[1], lineNumber, importedNames, problems);
      const bare = /^\s*import\s+([A-Za-z_$][\w$]*)\s+from/u.exec(code);
      if (bare) addImportedName(bare[1], lineNumber, importedNames, problems);
    } else if (!/^\s*(?:\/|\*|#!)/u.test(code)) {
      sawNonImport = true;
    }
  }

  // An unused import is dead weight and usually a leftover from a refactor.
  // `export { X } from "..."` re-exports straight from the source module, so it
  // does not consume a local import binding and must not count as a use.
  const body = lines
    .filter((line) => !/^\s*import\b/u.test(line))
    .filter((line) => !/^\s*export\b[^;]*\bfrom\b/u.test(line))
    .join("\n");
  for (const name of importedNames) {
    const usage = new RegExp(`\\b${name.replace(/[$]/gu, "\\$")}\\b`, "u");
    if (!usage.test(body)) {
      problems.push({ line: 0, id: "no-unused-import", message: `${name} is imported but never used` });
    }
  }

  return problems.map((problem) => ({ severity: "error", ...problem }));
}

const results = [];
for (const root of LINTED_ROOTS) {
  const absoluteRoot = path.join(PACKAGE_ROOT, root);
  for (const relative of await walkFiles(absoluteRoot)) {
    if (!relative.endsWith(".mjs") && !relative.endsWith(".js")) continue;
    const relativeToPackage = path.posix.join(root, relative);
    const problems = await lintFile(relativeToPackage, path.join(absoluteRoot, relative));
    if (problems.length) results.push({ file: relativeToPackage, problems });
  }
}

const allProblems = results.flatMap((entry) => entry.problems);
const errorCount = allProblems.filter((problem) => problem.severity === "error").length;
const warningCount = allProblems.length - errorCount;
const report = {
  scope: "Dependency-free repository lint over src, scripts, and tests",
  rules: [...RULES.map((rule) => rule.id), "no-console", "no-unused-import", "no-duplicate-import", "imports-first", "max-line-length", "no-crlf", "eof-newline", "no-triple-blank-line"].sort(),
  files: results.length,
  errors: errorCount,
  warnings: warningCount,
  pass: errorCount === 0,
  results,
};
process.stdout.write(`${JSON.stringify(report, null, 2)}\n`);
process.exitCode = report.pass ? 0 : 1;
