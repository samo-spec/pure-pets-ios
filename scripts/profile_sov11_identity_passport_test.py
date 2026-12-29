from pathlib import Path
r=Path(__file__).resolve().parents[1]/'Pure Pets/MainApp/UserFiles'
p=(r/'ProfileVC.m').read_text()
a=(r/'UsesHelpers/ProfileCells/PPProfileAddressCell.m').read_text()
c=(r/'UsesHelpers/ProfileCells/PPProfileActionCell.m').read_text()
assert 'PPProfilePortraitCell' in p and 'pp_keysForSection:' in p
assert '@[@"firstName", @"lastName", @"countryID"]' in p
assert '@[@"mobileLocal", @"userEmail", @"userAbout"]' in p
assert 'pp_profileFieldSurfaceColor' in p and 'style.minimumSingleLineFieldHeight = 48' in p
assert 'return 16.0;' in p.split('static CGFloat PPProfileBottomBarClearance',1)[1].split('}',1)[0]
assert 'badgeSpacer' in a and 'badgeLabel.adjustsFontForContentSizeCategory = YES' in a
assert '[PPStitchedHero compactFabricView]' in p and 'profile.reviewEmail' in p
assert 'pp_canReviewPendingEmail' in p and 'pp_presentEmailVerificationPending:self.pendingVerificationEmail' in p
assert 'self.tableAboveDraftBar' in p and 'self.tableAtSafeBottom' in p
assert 'self.actionIconPlate.backgroundColor' in c and 'self.actionChevron.hidden = destructive' in c
print('PASS identity passport surface contracts')
