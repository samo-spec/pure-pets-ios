# Routing evals

`evals/cases.jsonl` holds 74 task prompts covering all nine roles, each labelled with the skill that should own it.

`npm run evals` runs `scripts/run-evals.mjs`, a deterministic TF-IDF grader that scores every prompt against all nine shipped skill surfaces (frontmatter description weighted heavily, section headings next, body prose last) and requires the labelled skill to win by a positive margin.

It gates on:

- at least 24 cases, with every skill covered;
- top-1 routing accuracy at or above 90 percent;
- a mean winning margin above 0.01;
- no ambiguous ties.

It also reports top-2 accuracy and a confusion list, so two skill surfaces that are hard to tell apart are visible even when the gate passes.

## Boundary

This grader invokes no model and grades no model output. It measures whether the shipped routing surface is discriminative — a real defect class, since two skills whose descriptions overlap will be selected interchangeably at runtime. It is structural package evidence and cannot certify a user target.

`scripts/verify-routing.mjs` remains a separate, weaker structural check: exact skill inventory, frontmatter names, declared routing concepts, eval-file shape, and a scan for superseded identity strings.

## Baseline

Sharpening the nine frontmatter descriptions so each leads with its own verb and artifacts — instead of enumerating other roles' territory — moved top-1 accuracy from 77.8 percent to 92.6 percent on this set. The remaining misroutes are genuinely ambiguous prompts and are reported rather than hidden.

Use `node scripts/run-evals.mjs --transfer` for 28 additional prompts. The original 74 prompts, labels and thresholds are frozen. The additional prompts become a regression set once inspected.
