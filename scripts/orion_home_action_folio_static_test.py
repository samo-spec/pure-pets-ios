"""Source-contract checks for the hero redesign, not physical-device certification."""
from pathlib import Path
root=Path(__file__).resolve().parents[1]/'Pure Pets/MainApp'
home=(root/'ModrenAppVC/SwiftUIHome/Views/HomeView.swift').read_text()
policy=(root/'ModrenAppVC/SwiftUIHome/Presentation/PPHomePresentationPlan.swift').read_text()
rail=(root/'PAYMENTS/CartAndOrdersFiles/PPOrderLivingHandoffRail.swift').read_text()
part=home.split('private struct HomeLivingCompanionSurface',1)[1].split('// MARK: - Sovereign V12 contextual shortcut deck',1)[0]
call=home.split('private var livingCompanionIndex:',1)[1].split('/// Section 0 keeps',1)[0]
primary=part.split('private var primaryAction:',1)[1].split('private func secondaryAction',1)[0]
checks={
'Guest order privacy': 'order: state.isUserLoggedIn ? state.featuredOrder : nil' in call,
'Preserved action authority': 'store.performLivingCompanionAction(action, petID: petID, orderID: orderID, categoryID: state.selectedMainKindID)' in call,
'Preserved deterministic policy': 'plan: store.livingCompanionPlan(reminderTiming: reminder?.timing)' in call and 'let primary: HomeLivingCompanionAction' in policy,
'One primary button': primary.count('Button { onSelect(action) }')==1,
'Canonical order status': 'statusKey: order.statusKey' in primary and 'order.statusTitle' in primary,
'No simulated order percent': 'ProgressView(value:' not in primary and 'orderProgress' not in primary,
'Journey has stable order identity': '.id(order.id)' in primary,
'RTL': 'isRightToLeft: Language.isRTL()' in primary,
'Real active stage only': 'currentIndex' in rail and 'position(x: currentX, y: y)' in rail,
'No continuous animation for terminal, background or reduce motion': '!reduceMotion && !terminal && scenePhase == .active' in rail,
'Readable primary CTA and type': 'minHeight: 48' in primary and '.fixedSize(horizontal: false, vertical: true)' in primary,
'Secondary activity and discovery unchanged in authority': 'ForEach(plan.activity)' in part and 'ForEach(plan.discovery)' in part,
'No decorative hero gradient': 'LinearGradient' not in part,
'Accessible primary identifier': 'home.hero.primaryAction' in primary,
}
for k,v in checks.items():
 assert v,k
 print('PASS',k)
print(f'{len(checks)}/{len(checks)} hero source-contract checks passed')
