import assert from "node:assert/strict";
import test from "node:test";
import { auditAndroidComposeSource } from "../src/analyzers/android-compose-source.mjs";

const has = (result, id) => result.findingIds.includes(id);

test("Android checks are static hints, never false production certification", () => {
  const result = auditAndroidComposeSource('Text(text = stringResource(R.string.welcome))');
  assert.equal(result.platform, "android");
  assert.equal(result.classification, "STATIC_HINT");
  assert.equal(result.requiresBuildVerification, true);
  assert.equal(result.requiresNativeRuntimeVerification, true);
  assert.equal(result.certified, false);
  assert.ok(result.limitations.length >= 2);
});

test("Detects unlocalized visible Kotlin Compose text", () => {
  const result = auditAndroidComposeSource('Text(text = "Pay now")');
  assert.equal(has(result, "hardcoded-user-facing-string"), true);
  assert.equal(has(auditAndroidComposeSource('Text(text = stringResource(R.string.pay_now))'), "hardcoded-user-facing-string"), false);
  assert.equal(has(auditAndroidComposeSource('Text(text = "order.title")'), "hardcoded-user-facing-string"), false);
});

test("Flags Android navigation and physical-direction drift for review", () => {
  const result = auditAndroidComposeSource('NavHost(navController = rememberNavController(), startDestination = "home") { }\nModifier.padding(left = 8.dp)');
  assert.equal(has(result, "navigation-architecture-review"), true);
  assert.equal(has(result, "physical-direction-layout"), true);
});

test("Checks brand-font substitution while respecting explicit source-backed Compose typography", () => {
  const result = auditAndroidComposeSource('Text("Title", fontFamily = FontFamily.Default)', { expectedFont: "Beiruti" });
  assert.equal(has(result, "font-family-substitution-review"), true);
  const safe = auditAndroidComposeSource('Text(text = stringResource(R.string.title), style = MaterialTheme.typography.titleLarge)', { expectedFont: "Beiruti" });
  assert.equal(has(safe, "font-family-substitution-review"), false);
});

test("Flags hardcoded font dimensions and unchecked infinite motion", () => {
  const result = auditAndroidComposeSource('Text(text = stringResource(R.string.title), fontSize = 16.dp)\nval shimmer = rememberInfiniteTransition(label = "shimmer")');
  assert.equal(has(result, "font-unit-mismatch"), true);
  assert.equal(has(result, "infinite-motion-reduced-path-review"), true);
});

test("Ignores comments and avoids promising runtime accessibility evidence", () => {
  const source = '// Text(text = "Unlocalized")\n/* NavHost(navController, startDestination = "home") */\nText(text = stringResource(R.string.welcome), style = MaterialTheme.typography.bodyLarge)';
  const result = auditAndroidComposeSource(source, { expectedFont: "Beiruti" });
  assert.deepEqual(result.findings, []);
  assert.equal(result.requiresNativeRuntimeVerification, true);
});

test("Flags unstable LazyColumn identity and accepts an immutable item key", () => {
  const unstable = auditAndroidComposeSource(`
    LazyColumn {
      items(pets) { pet -> Text(text = stringResource(pet.name)) }
    }
  `);
  assert.equal(has(unstable, "unstable-lazy-list-identity"), true);
  const stable = auditAndroidComposeSource(`
    LazyColumn {
      items(pets, key = { pet -> pet.id }) { pet -> Text(text = stringResource(pet.name)) }
    }
  `);
  assert.equal(has(stable, "unstable-lazy-list-identity"), false);
});

test("Flags unlabeled icon actions and custom gestures without explicit semantics", () => {
  const result = auditAndroidComposeSource(`
    IconButton(onClick = { openProfile() }) {
      Icon(imageVector = Icons.Default.Person, contentDescription = null)
    }
    Modifier.pointerInput(Unit) { detectTapGestures { openProfile() } }
  `);
  assert.equal(has(result, "icon-button-accessibility-label-review"), true);
  assert.equal(has(result, "gesture-only-action-review"), true);
  const accessible = auditAndroidComposeSource(`
    IconButton(onClick = { openProfile() }) {
      Icon(imageVector = Icons.Default.Person, contentDescription = stringResource(R.string.profile))
    }
    Modifier.semantics { role = Role.Button; contentDescription = "Open profile" }
      .pointerInput(Unit) { detectTapGestures { openProfile() } }
  `);
  assert.equal(has(accessible, "icon-button-accessibility-label-review"), false);
  assert.equal(has(accessible, "gesture-only-action-review"), false);
});

test("Rejects invalid and excessively long source", () => {
  assert.throws(() => auditAndroidComposeSource(null), /source must be a string/);
  assert.throws(() => auditAndroidComposeSource("x".repeat(1_000_001)), /1 MB/);
});
