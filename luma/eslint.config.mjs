// ESLint is intentionally NOT a devDependency: this package ships zero
// dependencies, which is a deliberate supply-chain property. CI runs a pinned
// `npx eslint@9` against this config for the checks that need a real parser;
// `npm run lint` provides the dependency-free rules that must hold locally with
// nothing installed.

export default [
  {
    files: ["src/**/*.mjs", "scripts/**/*.mjs", "tests/**/*.mjs"],
    languageOptions: {
      ecmaVersion: 2024,
      sourceType: "module",
      globals: {
        Buffer: "readonly",
        URL: "readonly",
        clearInterval: "readonly",
        clearTimeout: "readonly",
        console: "readonly",
        process: "readonly",
        setInterval: "readonly",
        setTimeout: "readonly",
        structuredClone: "readonly",
      },
    },
    linterOptions: {
      reportUnusedDisableDirectives: "error",
    },
    rules: {
      // Correctness rules a lexical scanner cannot reliably reproduce.
      "no-unused-vars": ["error", { args: "none", caughtErrors: "none", ignoreRestSiblings: true }],
      "no-undef": "error",
      "no-const-assign": "error",
      "no-dupe-args": "error",
      "no-dupe-class-members": "error",
      "no-dupe-keys": "error",
      "no-duplicate-case": "error",
      "no-func-assign": "error",
      "no-import-assign": "error",
      "no-invalid-regexp": "error",
      "no-misleading-character-class": "error",
      "no-obj-calls": "error",
      "no-self-assign": "error",
      "no-self-compare": "error",
      "no-sparse-arrays": "error",
      "no-template-curly-in-string": "error",
      "no-unreachable": "error",
      "no-unsafe-finally": "error",
      "no-unsafe-negation": "error",
      "use-isnan": "error",
      "valid-typeof": "error",
      "require-atomic-updates": "error",
      "no-async-promise-executor": "error",
      "no-await-in-loop": "off",
      "no-promise-executor-return": "error",
      "no-return-await": "error",
      // Off by design: the MCP tool registry and several test doubles implement a
      // uniformly-awaited async interface, so an async signature is part of the
      // contract even when a particular handler performs no await.
      "require-await": "off",

      // Style rules that overlap scripts/lint.mjs, kept here so a contributor
      // running only ESLint still sees them.
      eqeqeq: ["error", "always"],
      "no-var": "error",
      "prefer-const": "error",
      "no-eval": "error",
      "no-implied-eval": "error",
      "no-new-func": "error",
      "no-debugger": "error",
      "no-console": "off",
    },
  },
];
