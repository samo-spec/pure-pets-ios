import assert from "node:assert/strict";
import test from "node:test";

import {
  PREFERRED_IOS_DEVICE_MODEL,
  resolveExecutionPolicy,
} from "../src/core/execution-policy.mjs";

test("prefers the connected physical iPhone 13 Pro Max and never selects a simulator", () => {
  const result = resolveExecutionPolicy({
    remainingUsagePercent: 80,
    connectedDevices: [
      { id: "sim", model: PREFERRED_IOS_DEVICE_MODEL, kind: "simulator", connected: true },
      { id: "phone-other", model: "iPhone 15", kind: "physical", connected: true },
      { id: "phone-preferred", model: PREFERRED_IOS_DEVICE_MODEL, kind: "physical", connected: true },
    ],
  });
  assert.equal(result.simulatorAllowed, false);
  assert.equal(result.selectedDevice.id, "phone-preferred");
  assert.equal(result.deviceStatus, "CONNECTED_PHYSICAL_DEVICE");
  assert.equal(result.defaultDerivedDataOnly, true);
  assert.equal(result.usesDefaultDerivedData, true);
  assert.equal(result.nativeBuildAllowed, true);
});

test("skips tests at twenty percent or less without claiming a pass", () => {
  for (const remainingUsagePercent of [20, 0]) {
    const result = resolveExecutionPolicy({ remainingUsagePercent });
    assert.equal(result.skipTests, true);
    assert.equal(result.testingStatus, "BLOCKED/UNVERIFIED");
  }
  assert.equal(resolveExecutionPolicy({ remainingUsagePercent: 20.01 }).skipTests, false);
  assert.equal(resolveExecutionPolicy({}).usageKnown, false);
  assert.throws(() => resolveExecutionPolicy({ remainingUsagePercent: "unknown" }), /0 to 100/);
});

test("rejects every custom native DerivedData path", () => {
  const device = [{ id: "phone", model: PREFERRED_IOS_DEVICE_MODEL, kind: "physical", connected: true }];
  const defaultResult = resolveExecutionPolicy({ remainingUsagePercent: 90, connectedDevices: device });
  assert.equal(defaultResult.nativeBuildAllowed, true);
  const customResult = resolveExecutionPolicy({
    remainingUsagePercent: 90,
    connectedDevices: device,
    derivedDataPath: "/tmp/custom-derived-data",
  });
  assert.equal(customResult.usesDefaultDerivedData, false);
  assert.equal(customResult.nativeBuildAllowed, false);
  assert.equal(customResult.buildDestinationStatus, "BLOCKED/UNVERIFIED");
});
