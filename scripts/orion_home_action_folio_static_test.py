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
'No continuous animation for terminal, background or reduce motion': '!terminal && scenePhase == .active' in rail and '!reduceMotion' in rail,
'Readable primary CTA and type': 'minHeight: 48' in primary and '.fixedSize(horizontal: false, vertical: true)' in primary,
'Secondary activity and discovery retain plan authority; duplicate companion route removed only when the header is actionable': 'ForEach(plan.activity)' in part and 'ForEach(visibleDiscovery)' in part and 'return plan.discovery.filter { $0 != .pets }' in part and 'return plan.discovery' in part and 'if signedIn && !hasPet && order != nil' in part and 'if hasPet || !signedIn || order != nil' in part,
'No decorative hero gradient': 'LinearGradient' not in part,
'Accessible primary identifier': 'home.hero.primaryAction' in primary,
'Middle hero background always uses brand color': 'private var primaryFill: Color { .ppPrimaryDarker }' in part and 'primaryCategoryAccent' not in part and 'primaryCategoryAccent:' not in call,
'Category selector follows the Shop shared accent preference': 'selectionAccent: selectedCategoryAccent' in (root/'ModrenAppVC/SwiftUIHome/Views/HomeComponents.swift').read_text() and 'pp.marketplace.usesMainKindAccentColors' in (root/'ModrenAppVC/SwiftUIHome/Views/HomeComponents.swift').read_text() and 'selectionAccent ?? Color.ppAccentText' in (root/'ModrenAppVC/SwiftUIHome/Views/HomeComponents.swift').read_text(),
'Accent follows selected profile, not browsing scope': 'store.selectedPriorityPet?.categoryID' in home.split('private var selectedPetCategoryAccent:', 1)[1].split('private var companionCategoryAccent:', 1)[0],
'Brand fallback preserved': 'private var primaryFill: Color { .ppPrimaryDarker }' in part,
'Middle banner preserves fill with fixed white ink': '.background(primaryFill)' in primary and '.foregroundStyle(primaryInk)' in primary and 'private var primaryInk: Color { .white }' in part and 'whiteContrast >= blackContrast' not in part,
'Companion rail contrast with backward-compatible default': 'companionForeground: primaryInk' in primary and 'companionForeground: Color = .white' in rail,
'Pet and preference changes rebuild the home state': 'self.state.selectedPetID = pet.id' in store and 'PPMarketplaceAccentColorPreferenceDidChangeNotification' in store and 'self.rebuildState()' in store,
'Switch menu exposes the conditional all-categories action': 'if showsBrowseAllCategoriesAction' in components and 'Button(action: onBrowseAllCategories)' in components and 'home.hero.switchPet.browseAllCategories' in components and 'showsBrowseAllCategoriesAction: state.selectedMainKindID != nil' in call,
'All-categories action clears category scope but preserves selected profile': 'func browseAllMarketplaceCategories()' in store and 'UserDefaults.standard.set(-1, forKey: Self.selectedMainKindKey)' in store and 'self.state.selectedMainKindID = nil' in store and 'self.rebuildState()' in store and 'self.state.selectedPetID =' not in store.split('func browseAllMarketplaceCategories()',1)[1].split('func openPetProfiles()',1)[0] and 'forKey: Self.selectedPetKey' not in store.split('func browseAllMarketplaceCategories()',1)[1].split('func openPetProfiles()',1)[0],
'All-categories action refreshes only affected Home sections and cancels stale navigation': 'pendingCategoryNavigationWorkItem?.cancel()' in store.split('func browseAllMarketplaceCategories()',1)[1].split('func openPetProfiles()',1)[0] and 'sectionIDsAffected(' in store.split('func browseAllMarketplaceCategories()',1)[1].split('func openPetProfiles()',1)[0] and 'queueOrPublishSectionDataReload(' in store.split('func browseAllMarketplaceCategories()',1)[1].split('func openPetProfiles()',1)[0],
'Personalized pet picks remain restorable': 'func restorePetContext()' in store and 'selectPet(pet)' in store.split('func restorePetContext()',1)[1].split('var heroPetContextDetail',1)[0],
'All-category state has accurate bilingual copy': 'home_pet_context_all_categories' in store and 'home_context_browse_all_categories' in components and 'home_context_browse_all_categories' in (root/'../ar.lproj/Localizable.strings').read_text() and 'home_context_browse_all_categories' in (root/'../en.lproj/Localizable.strings').read_text(),
'Browse-all retains the profile identity and restore action': 'selectedPet: state.isUserLoggedIn ? store.selectedPriorityPet : nil' in call and 'restoreTitle: state.isUserLoggedIn ? store.restorePetContextTitle : nil' in call and 'func restorePetContext()' in store,
'Active order retains the interactive top add-companion identity when no pet exists': 'if hasPet || !signedIn || order != nil {' in part and 'identity()' in part.split('if hasPet || !signedIn || order != nil {',1)[1].split('} else {',1)[0] and 'onOpenProfiles: store.openPetProfiles' in call and 'Button(action: onOpenProfiles)' in components and 'home_context_add_pet' in components and 'home_companion_add_detail' in components,
'No-profile state keeps original add-profile plus action': '.accessibilityIdentifier("home.hero.addPet")' in components and 'HomeCompanionTag(pet: pet, accent: accentInk, showsAdd: pet == nil)' in components and 'Image(systemName: pet == nil ? "plus" : "pawprint.fill")' in components,

}
for k,v in checks.items():
 assert v,k
 print('PASS',k)
print(f'{len(checks)}/{len(checks)} hero source-contract checks passed')
