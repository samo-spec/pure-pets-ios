from pathlib import Path
r=Path(__file__).resolve().parents[1]/'Pure Pets/MainApp/UserFiles'
p=(r/'ProfileVC.m').read_text()
a=(r/'UsesHelpers/ProfileCells/PPProfileAddressCell.m').read_text()
c=(r/'UsesHelpers/ProfileCells/PPProfileActionCell.m').read_text()
assert 'profileIdentityAtmosphere' in p and 'pp_profileSectionSymbolForSection' in p
assert 'PPFormEngineView' in p and 'fieldCornerRadius' in p
for k in ('username','firstname','lastname','country','mobile','email','about'):
    assert 'fieldWithIdentifier:@"'+k+'"' in p
for k in ('updateUserData','openAddressFormForNew','openAddressFormFor:','logoutTapped','didTapAddPhoto','PPPetProfilesViewController'):
    assert k in p
assert 'addressIdentityStack' in a and 'address.isDefault' in a and 'address.displayName' in a
assert 'actionIconPlate' in c and 'prepareForReuse' in c and 'UIAccessibilityTraitButton' in c
print('PASS SOV11 profile presentation and preserved entry contracts')
