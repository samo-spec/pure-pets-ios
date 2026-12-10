# Context validation

The current target is PPPetPassportFolioScreen in PPPetProfileEditorSwiftUI.swift, hosted by PPPetPassportFolioHostingController. UIKit remains the navigation owner. The local SwiftUI Page state switches among identity, care, and share.

Source inspection confirms:
- Pet name, species/category, breed, and portrait are read from the existing public pet profile/presentation state.
- Birth date and sex are read from the owner-only passport store.
- Care journal data is managed separately by PPCompanionCareJournalStore.
- The share renderer accepts only name, species, breed, and portrait, then adds owner-reported provenance.
- The activity sheet is UIActivityViewController via PPPetPassportActivitySheet.
- Session validity, owner UID checks, account-switch invalidation, and reload behavior already exist and are preserved.

No backend, Firebase, public serialization, navigation-host, pet editor, or care-journal changes are in scope.
