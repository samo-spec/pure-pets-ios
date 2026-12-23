import { createPrivateKey, sign as ed25519Sign } from "node:crypto";

import { roleSignaturePayload } from "./trust.mjs";

/**
 * Ed25519 role signing for evidence-producing tooling.
 *
 * This module is deliberately NOT re-exported from `src/evidence/index.mjs`. In
 * V5, `signRoleStatement` was part of the package's public surface, so the same
 * process that assembled a bundle could also mint every signature that judged
 * it. Signing now lives behind an internal path, and — more importantly — a
 * minted key is worthless unless the host-anchored signer registry in the trust
 * context already names its keyId, role, principal, and SPKI digest.
 *
 * Verification never imports this module.
 */

export function signRoleStatement({ domain, policySha256, keyId, role, signedAt, statement, privateKey }) {
  const key = privateKey?.type === "private" ? privateKey : createPrivateKey(privateKey);
  if (key.asymmetricKeyType !== "ed25519") throw new Error("role signatures require an Ed25519 private key");
  return ed25519Sign(
    null,
    roleSignaturePayload({ domain, policySha256, keyId, role, signedAt, statement }),
    key,
  ).toString("base64");
}
