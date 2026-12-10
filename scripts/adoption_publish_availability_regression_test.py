from pathlib import Path
s=(Path(__file__).resolve().parents[1]/'Pure Pets/MainApp/AdoptPet/AddAdoptPetScreen.swift').read_text()
assert 'guard !isSubmitting, isCommunityAdoptionActive else' in s, 'Disabled community must not start publishing'
assert s.count('.disabled(store.isSubmitting || !store.isCommunityAdoptionActive)') == 2, 'Both layouts must reflect availability'
assert '.safeAreaInset(edge: .bottom, spacing: 0)' in s, 'Dock must reserve actual space'
assert 'if !keyboardVisible' in s, 'Dock must yield to keyboard'
assert 'UIResponder.resignFirstResponder' in s[s.index('private var floatingActionDock'):s.index('private func formattedAge',s.index('private var floatingActionDock'))], 'Publish must dismiss keyboard'
print('5 adoption availability and keyboard source checks passed')
