# Acceptance criteria

1. The pet is recognizable immediately from portrait, name, taxonomy and age.
2. Owner-reported birth date and sex are visually separated from the public identity surface and clearly sourced.
3. Edit passport and share-preview remain discoverable as secondary actions; View care records remains the existing primary action.
4. The share preview is the exact image passed to the native activity sheet.
5. The shared artifact contains only name, species/category, optional breed, portrait/placeholder and owner-reported provenance.
6. Private owner fields, care history, veterinary records, IDs and account metadata never enter the share renderer or activity payload.
7. Arabic RTL and English LTR use logical alignment and bidi isolation; dates retain the existing locale-aware formatter.
8. Dynamic Type reflows the identity card, details and action rail through accessibility sizes.
9. Reduce Motion disables the local page transition.
10. Existing session, loading, retry, empty, back, edit, care and native share-sheet behavior remains intact.
11. The Care page, editor, app tab bar, UIKit route and unrelated worktree changes remain unchanged.
