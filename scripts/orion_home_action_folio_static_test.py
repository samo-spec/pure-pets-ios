"""Source-contract checks for the hero redesign, not physical-device certification."""
from pathlib import Path
root=Path(__file__).resolve().parents[1]/'Pure Pets/MainApp'
home=(root/'ModrenAppVC/SwiftUIHome/Views/HomeView.swift').read_text()
policy=(root/'ModrenAppVC/SwiftUIHome/Presentation/PPHomePresentationPlan.swift').read_text()
rail=(root/'PAYMENTS/CartAndOrdersFiles/PPOrderLivingHandoffRail.swift').read_text()
store=(root/'ModrenAppVC/SwiftUIHome/State/HomeStore.swift').read_text()
components=(root/'ModrenAppVC/SwiftUIHome/Views/HomeComponents.swift').read_text()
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
'No continuous animation for terminal, background or reduce motion': '!terminal && companionApplicationActive' in rail and '!reduceMotion' in rail,
'Readable primary CTA and type': 'minHeight: 48' in primary and '.fixedSize(horizontal: false, vertical: true)' in primary,
'Secondary activity and discovery retain plan authority; duplicate companion route removed only when the header is actionable': 'ForEach(plan.activity)' in part and 'ForEach(visibleDiscovery)' in part and 'return plan.discovery.filter { $0 != .pets }' in part and 'return plan.discovery' in part and 'if signedIn && !hasPet && order != nil' in part and 'if hasPet || !signedIn || order != nil' in part,
'Background depth is scoped to the middle action panel': part.count('LinearGradient(')==1 and 'private var primaryPanelBackground: some View' in part,
'Accessible primary identifier': 'home.hero.primaryAction' in primary,
'Middle hero background always uses brand color': 'UIColor.ppPrimaryDarker.resolvedColor(with: traits)' in part and 'Color(uiColor: resolvedPrimaryBrandColor)' in part and 'primaryCategoryAccent' not in part and 'primaryCategoryAccent:' not in call,
'Category selector follows the Shop shared accent preference': 'selectionAccent: selectedCategoryAccent' in (root/'ModrenAppVC/SwiftUIHome/Views/HomeComponents.swift').read_text() and 'pp.marketplace.usesMainKindAccentColors' in (root/'ModrenAppVC/SwiftUIHome/Views/HomeComponents.swift').read_text() and 'selectionAccent ?? Color.ppAccentText' in (root/'ModrenAppVC/SwiftUIHome/Views/HomeComponents.swift').read_text(),
'Accent follows selected profile, not browsing scope': 'store.selectedPriorityPet?.categoryID' in home.split('private var selectedPetCategoryAccent:', 1)[1].split('private var companionCategoryAccent:', 1)[0],
'Brand fallback preserved': 'UIColor.ppPrimaryDarker.resolvedColor(with: traits)' in part and 'Color(uiColor: resolvedPrimaryBrandColor)' in part,
'Middle banner preserves fill with fixed white ink': '.background { primaryPanelBackground }' in primary and 'primaryFill' in part.split('private var primaryPanelBackground',1)[1].split('private var primaryAction:',1)[0] and '.foregroundStyle(primaryInk)' in primary and 'private var primaryInk: Color { .white }' in part and 'whiteContrast >= blackContrast' not in part,
'Companion rail contrast with backward-compatible default': 'companionForeground: primaryInk' in primary and 'companionForeground: Color = .white' in rail,
'Pet and preference changes rebuild the home state': 'self.state.selectedPetID = pet.id' in store and 'PPMarketplaceAccentColorPreferenceDidChangeNotification' in store and 'self.rebuildState()' in store,
'Switch menu keeps all categories visible with selected-state feedback': 'if let onBrowseAllCategories' in components and 'Button(action: onBrowseAllCategories)' in components and 'home.hero.switchPet.browseAllCategories' in components and '.disabled(isBrowsingAllCategories)' in components and 'isBrowsingAllCategories: state.selectedMainKindID == nil' in call,
'All-categories action clears category scope but preserves selected profile': 'func browseAllMarketplaceCategories()' in store and 'UserDefaults.standard.set(-1, forKey: Self.selectedMainKindKey)' in store and 'self.state.selectedMainKindID = nil' in store and 'self.rebuildState()' in store and 'self.state.selectedPetID =' not in store.split('func browseAllMarketplaceCategories()',1)[1].split('func openPetProfiles()',1)[0] and 'forKey: Self.selectedPetKey' not in store.split('func browseAllMarketplaceCategories()',1)[1].split('func openPetProfiles()',1)[0],
'All-categories action refreshes only affected Home sections and cancels stale navigation': 'pendingCategoryNavigationWorkItem?.cancel()' in store.split('func browseAllMarketplaceCategories()',1)[1].split('func openPetProfiles()',1)[0] and 'sectionIDsAffected(' in store.split('func browseAllMarketplaceCategories()',1)[1].split('func openPetProfiles()',1)[0] and 'queueOrPublishSectionDataReload(' in store.split('func browseAllMarketplaceCategories()',1)[1].split('func openPetProfiles()',1)[0],
'Personalized pet picks remain restorable': 'func restorePetContext()' in store and 'selectPet(pet)' in store.split('func restorePetContext()',1)[1].split('var heroPetContextDetail',1)[0],
'All-category state has accurate bilingual copy': 'home_pet_context_all_categories' in store and all(key in components and key in (root/'../ar.lproj/Localizable.strings').read_text() and key in (root/'../en.lproj/Localizable.strings').read_text() for key in ('home_companion_menu_all_categories', 'home_companion_menu_manage_pets')),
'Browse-all retains the profile identity and restore action': 'selectedPet: state.isUserLoggedIn ? store.selectedPriorityPet : nil' in call and 'restoreTitle: state.isUserLoggedIn ? store.restorePetContextTitle : nil' in call and 'func restorePetContext()' in store,
'Active order retains the interactive top add-companion identity when no pet exists': 'if hasPet || !signedIn || order != nil {' in part and 'identity()' in part.split('if hasPet || !signedIn || order != nil {',1)[1].split('} else {',1)[0] and 'onOpenProfiles: store.openPetProfiles' in call and 'Button(action: onOpenProfiles)' in components and 'home_context_add_pet' in components and 'home_companion_add_detail' in components,
'No-profile state keeps original add-profile plus action': '.accessibilityIdentifier("home.hero.addPet")' in components and 'HomeCompanionTag(pet: pet, accent: accentInk, showsAdd: pet == nil)' in components and 'Image(systemName: pet == nil ? "plus" : "pawprint.fill")' in components,

}
checks.update({
    'Personalized discovery uses signed-in matching profile only': 'discoveryPetName: state.isUserLoggedIn ? store.personalizedPetName : nil' in call and 'categoryID == state.selectedMainKindID else { return nil }' in store.split('var personalizedPetName:',1)[1].split('var restorePetContextTitle:',1)[0],
    'Personalization limited to idle store discovery': 'if action == .stores, let name = discoveryPetName' in primary and 'return title(action)' in primary,
    'Selected species emblem and generic fallback': 'action == .stores && discoveryPetName != nil ? discoveryCategorySymbol : symbol(action)' in primary and 'discoveryCategorySymbol: HomeCategoryModel.indicatorSymbol(for: store.selectedCategory)' in call,
    'Trailing emblem has accessible large-type fallback': 'if typeSize < .xxLarge' in primary and 'primaryEmblem(action)' in primary and '.frame(width: 60, height: 60)' in primary and '.allowsHitTesting(false)' in primary,
    'Order rail retains full width and canonical data': 'if featured != nil {\n                    primaryHeadlineBlock' in primary and 'PPOrderLivingHandoffRail(' in primary and 'featured?.statusHint ?? primaryDetail(action)' in primary,
    'Personalized discovery copy exists in both languages': all(key in (root / ('../'+lang+'.lproj/Localizable.strings')).read_text() for key in ['home_living_pet_discovery_title','home_living_pet_discovery_detail'] for lang in ['ar','en']),
})
checks.update({
    'Care reminder uses selected profile name without changing the actual reminder': 'if action == .care, let name = reminderPetName' in primary and 'reminderPetName: state.isUserLoggedIn ? store.selectedPriorityPet.flatMap' in call and 'reminderDetail: reminder?.detail' in call and 'case .care: return reminderDetail ??' in part,
    'Non-order CTA stays in the text lane beside its semantic emblem': 'VStack(alignment: .leading, spacing: PPSpace.sm) {\n                            primaryHeadlineBlock(headline, explanation: explanation, isOrder: false)\n                            primaryRouteLabel(actionTitle, action: action)' in primary,
    'Care copy distinguishes actual passed and upcoming schedules': 'reminderTiming == .datePassed' in primary and all(key in (root / ('../'+lang+'.lproj/Localizable.strings')).read_text() for key in ['home_living_pet_care_passed','home_living_pet_care_upcoming'] for lang in ['ar','en']),
})
checks.update({
    'Middle panel has compact continuous corners and side insets': 'RoundedRectangle(cornerRadius: 2, style: .continuous)' in part.split('private var primaryPanelShape:',1)[1].split('private var primaryAction:',1)[0] and 'private let primaryPanelInset: CGFloat = 2' in part and '.clipShape(primaryPanelShape)' in primary and '.contentShape(primaryPanelShape)' in primary and '.padding(.horizontal, primaryPanelInset)' in primary,
    'Middle panel retains independent interior padding and original vertical geometry': '.padding(.horizontal, PPSpace.md)' in primary and '.padding(.vertical, PPSpace.md)' in primary and 'minHeight: 48' in primary,
})
background=part.split('private var primaryPanelBackground',1)[1].split('private var primaryEmblemHalo:',1)[0]
halo=part.split('private var primaryEmblemHalo:',1)[1].split('private var primaryAction:',1)[0]
checks.update({
    'Static background resolves brand foundation on first render and mirrors reading lane': 'primaryFill' in background and 'layoutDirection == .rightToLeft' in background and 'colors: [primaryShade(0.78), primaryShade(0.96), primaryShade(1.07)]' in background and '.transaction { $0.animation = nil }' in background and 'TimelineView' not in background,
    'Halo respects order, text size and contrast': 'if featured != nil' in primary and 'if typeSize < .xxLarge' in primary and 'primaryEmblem(action)' in primary and '.background { primaryEmblemHalo }' in primary and 'if contrast != .increased' in halo,
    'Background cannot intercept input or accessibility': '.allowsHitTesting(false)' in background and '.accessibilityHidden(true)' in background and '.clipShape(primaryPanelShape)' in background,
    'Halo is centered on the icon and uses a local 24 FPS animation schedule and static fallback': halo.count('TimelineView(')==1 and '.animation(minimumInterval: 1.0 / 24.0)' in halo and 'if orbitMotionAllowed' in halo and 'dividingBy: 4.8' in halo and 'size.width / 2, y: size.height / 2' in halo and 'primaryHaloRings(phase: nil)' in halo and '.frame(width: 98, height: 98)' in halo,
    'Orbit uses independent UIKit lifecycle instead of order scene phase': 'allowsOrderMotion && orbitApplicationActive && orbitVisible' in part and 'UIApplication.shared.applicationState == .active' in part and 'UIApplication.didBecomeActiveNotification' in part and 'UIApplication.willResignActiveNotification' in part and '.onDisappear { orbitVisible = false }' in part and '!reduceMotion && !voiceOverEnabled && !switchControlEnabled' in part,
    'No expensive visual effects or unbounded animation transactions in background': all(token not in background + halo for token in ('withAnimation','repeatForever','.blur(','.drawingGroup(','.task(')),
    'Emblem fill and border are circular': primary.split('private func primaryEmblem',1)[1].split('private func primaryDetail',1)[0].count('Circle()') == 2,
})
checks['Single enlarged halo ring preserves the breathing amplitude'] = halo.count('context.stroke(Path(ellipseIn: bounds)') == 1 and 'for index in' not in halo and 'CGFloat(44 + wave * 3)' in halo
checks['Halo and emblem share plate fill with no double tint and room for expansion'] = 'context.fill(plate, with: .color(primaryEmblemPlateFill)' in halo and 'FillStyle(eoFill: true)' in halo and '.fill(primaryEmblemPlateFill)' in primary and '.padding(7)' in primary
for k,v in checks.items():
 assert v,k
 print('PASS',k)
print(f'{len(checks)}/{len(checks)} hero source-contract checks passed')
