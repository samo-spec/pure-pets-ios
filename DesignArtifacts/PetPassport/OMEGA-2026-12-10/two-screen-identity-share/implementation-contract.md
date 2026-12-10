# Implementation contract

## Source ownership
- Modify only PPPetPassportFolioScreen, PPPetPassportShareCardRenderer and the two Arabic/English localization files.
- Keep UIKit navigation ownership and the current local Page enum.
- Leave carePage and PPCompanionCareJournalStore unchanged.

## State and actions
- Identity page: public pet profile data + private owner-only birth date/sex; existing loading/retry/no-data states.
- Edit action calls the existing onEdit closure.
- Share-preview action renders the current allowlisted artifact and navigates to the share page.
- Persistent bottom action still routes identity to care, care to the record editor, and share to UIActivityViewController.
- Share-sheet tap reuses the current preview UIImage; it does not regenerate a different payload.

## Rendering and privacy
- Renderer inputs remain name/species/breed/portrait only.
- No ownerPassport fields, birth date, sex, care records, identifiers or account data are added.
- Use current PP semantic colors, Beiruti fonts, logical alignment and Unicode bidi isolation.
- No dependency, schema, Firebase, deployment or project-file changes.

## Validation
- Run focused source contract tests and existing passport regression tests.
- Build with Xcode for the connected iPhone 13 Pro Max.
- Capture native target screens if the existing authenticated device flow permits; do not claim VoiceOver, AX5, dark-mode or motion runtime proof without captures.
