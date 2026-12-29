from pathlib import Path
s=(Path(__file__).resolve().parents[1]/'Pure Pets/MainApp/AdoptPet/AddAdoptPetScreen.swift').read_text()
assert 'guard !isSubmitting, isCommunityAdoptionActive else' in s, 'Disabled community must not start publishing'
assert s.count('.disabled(store.isSubmitting || !store.isCommunityAdoptionActive)') == 2, 'Both layouts must reflect availability'
assert '.safeAreaInset(edge: .bottom, spacing: 0)' in s, 'Dock must reserve actual space'
assert 'if !keyboardVisible' in s, 'Dock must yield to keyboard'
assert 'UIResponder.resignFirstResponder' in s[s.index('private var floatingActionDock'):s.index('private func formattedAge',s.index('private var floatingActionDock'))], 'Publish must dismiss keyboard'
main = Path(__file__).resolve().parents[1]/'Pure Pets/MainApp'
host = (main/'AdoptPet/AddAdoptPetHostingController.swift').read_text()
ads = (main/'UserFiles/PPMyAdsNextGenView.swift').read_text()
assert 'oldUID == "guest", draftOwnerUID == oldUID' in s and 'signInForGuestDraft' in s
assert 'migrateDraft(from: "guest", to: draftOwnerUID)' not in s
assert s.count('self.canSubmit(as: currentUID)') >= 4, 'Recheck identity after async media and listing requests'
assert 'pet.ownerID == uid' in host and 'uid == PPCommunityService.customerUID' in host
assert 'case "pending_review": self.savedStatusKey = "adopt_result_review"' in s
assert s.count('AdoptionCorrectionNote(pet: store.editingPet)') == 2
assert ads.count('form.dismiss(animated: true)') == 2
print('Adoption availability, keyboard, correction and draft ownership source checks passed')
