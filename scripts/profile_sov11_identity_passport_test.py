from pathlib import Path
r=Path(__file__).resolve().parents[1]/'Pure Pets/MainApp/UserFiles'
p=(r/'ProfileVC.m').read_text()
a=(r/'UsesHelpers/ProfileCells/PPProfileAddressCell.m').read_text()
c=(r/'UsesHelpers/ProfileCells/PPProfileActionCell.m').read_text()
assert 'PPProfileDetailsFormCell' in p and 'PPProfileContactFormCell' in p
assert 'pp_profileFieldSurfaceColor' in p and 'style.stackSpacing = 4.0' in p
assert 'return 16.0;' in p.split('static CGFloat PPProfileBottomBarClearance',1)[1].split('}',1)[0]
assert 'badgeSpacer' in a and 'badgeLabel.adjustsFontForContentSizeCategory = YES' in a
assert 'profileIdentitySignature' in p and 'profile_contact_ribbon' in p
assert 'self.actionIconPlate.backgroundColor' in c and 'self.actionChevron.hidden = destructive' in c
print('PASS identity passport surface contracts')
