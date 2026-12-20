# Pure Pets Users iOS · Home hero · Option C

Applied locally on 20 December 2026 to the Living Companion ON view. The compact order tracker is the selected variant.

## Replace a pet illustration

In the iOS app target, open `Assets.xcassets` and expand `HomeHero`. Replace only the PNG in the matching image set. Keep the filename and the single universal image slot. The art faces right with a transparent background and sits on the bottom edge. Home mirrors it in English. Keep the face above the lowest 12 percent of the canvas.

| Image set | PNG | Current size | Where it appears |
| --- | --- | --- | --- |
| homeHeroCat | homeHeroCat.png | 432 × 324 | Guest search for All animals or Cats, and matching cat stores |
| homeHeroDog | homeHeroDog.png | 432 × 432 | Guest search for Dogs and matching dog stores |
| homeHeroBird | homeHeroBird.png | 432 × 432 | Guest search for Birds or Falcons, and matching stores in those categories |

Rebuild the app to include replacements. No Swift edits are needed to swap the art. Profile photos are separate. When the pet and browsing category differ, Home omits the personalized illustration. The layout also reserves space for text by omitting the art at narrow widths and larger text sizes.

## Implementation

- `HomeView.swift` contains the greeting, location picker, primary panel and artwork mapping. It uses the existing Home actions for orders, reminders, carts, search, discovery, adding a companion and offline retry.
- `PPOrderLivingHandoffRail.swift` uses the existing seven canonical steps in a compact Home presentation. It changes only when the confirmed status changes. Other rail presentations keep their existing behavior.
- `ar.lproj/Localizable.strings` and `en.lproj/Localizable.strings` supply the tracking label. The English past reminder uses shorter wording.
- `Assets.xcassets/HomeHero` contains the three independent image sets.

## Follow-up for the empty guest search panel

All animals has no category ID or title. Guest search now uses the kitten in this state without changing the selected category. Birds and Falcons share the bird asset, following the category rail grouping. Categories without matching art keep their full-width text. Square art fits within the search panel’s 102 pt minimum height. The layout can use an 80 pt illustration for compact search panels. Matching pet stores keep the 96 pt threshold.

The updated HomeView.swift passed syntax parsing and whitespace checks. The asset catalogs and PNGs were checked. Width estimates using the localized Beiruti text and a 24 pt allowance for the search symbol passed for 80 combinations of language, category and screen width at default text size. No new native build or on-device verification was performed for this follow-up. Verify guest launch with All animals selected, then select Dogs, Birds and Cats and return to All. Confirm the search filter, VoiceOver label and quick actions remain unchanged.

## Verification of the initial implementation

Swift syntax, both localization files, the Xcode project file, the 49 localized hero keys, PNG transparency and hashes, image set references and Git whitespace checks passed. Source comparison confirmed the existing pet identity and switcher, secondary actions, category and restore controls, bottom actions, OFF layout, route handlers and order mapping are unchanged.

The requested iPhone build caught a stale greeting icon color reference in HomeView.swift. Changed it to the existing contrast-aware primaryAccentInk. On retry both changed Swift files compiled, and Xcode recognized homeHeroCat, homeHeroDog and homeHeroBird as separate image resources. The linker could not write Pure Pets.debug.dylib because the Mac ran out of space (errno 28). Installation and launch remain pending.

Build logs on the Mac

- `/Users/mohammedahmed/Library/Developer/Xcode/DerivedData/PurePetsCLI/Logs/ios-users-20261220-031512.log`
- `/Users/mohammedahmed/Library/Developer/Xcode/DerivedData/PurePetsCLI/Logs/ios-users-20261220-032047.log`

Device verification remains open. Check Arabic and English, larger type, VoiceOver, Reduce Motion, dark appearance, long locations, category changes and the two reference cases on a physical iPhone. The approved preview is a design reference.
