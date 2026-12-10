# Pet Passport native device observations

Date: 2026-12-10. Target: consumer `Pure Pets` scheme, Debug, connected iPhone 13 Pro Max (`SAM iPhone`), iOS 27.2.1. Build/install/launch were performed in the Xcode application; screen interaction and capture used Xcode's bundled Device Hub. Workspace Settings confirmed default DerivedData.

## Observed results

- Final build: started 18:38:13, succeeded 18:38:47, 33.8 seconds; Xcode reported 776 warnings. The exported report is `xcode-final-build.txt`.
- Install and launch: installed in 10.0 seconds; `com.PB.Pure-Bird` launched as PID 29822. The exported report is `xcode-final-launch.txt`.
- Identity: real saved profile/portrait and owner-only date/sex appeared in Arabic RTL, with owner-reported provenance and a main action above the persistent tab bar.
- Care: owner entries loaded separately from the clinical collection; a clinical empty state was visible after loading.
- Share: the preview showed the minimal card and exclusions. The system share sheet opened and cancelled back to preview without a success claim. No recipient was selected.
- Edit: the established profile editor opened and returned without saving.
- Regression correction: scrolling care and using Back now returns to the top of the identity cover. `passport-identity-return-ar-light-final.png` captures that result on the final build. The earlier three PNGs are explicitly labeled as the first successful build in `captures.json`.

## Evidence boundary

The PNGs are captures from the physical phone, not mockups. Byte counts and SHA-256 hashes for captures and reports are in `captures.json`. The final source mtime preceded the final build; the manifest records the source bytes observed when finishing this review. This is a bounded host review without signed independent target certification.

English, dark mode, AX5, VoiceOver, injected network errors, account switching, completed recipient export, save/conflict mutations, motion and measured performance remain unverified. The existing editor emitted transient PPFormEngine width-constraint diagnostics in Xcode; its visible opening is not proof that its layout is warning-free.

No backend, permission, rule or deployment change was made for this device verification. No unrelated lock-screen, contacts, account-menu or share-recipient capture is included.
