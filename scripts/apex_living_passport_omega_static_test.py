"""Source-bound Living Passport checks; not native rendering or motion proof."""
from pathlib import Path
import unittest
R = Path(__file__).resolve().parents[1] / 'Pure Pets/MainApp/ModrenAppVC/SwiftUIHome'
H = (R/'Views/HomeView.swift').read_text()
C = (R/'Views/HomeComponents.swift').read_text()
S = (R/'State/HomeStore.swift').read_text()
P = (R/'Presentation/PPHomePresentationPlan.swift').read_text()
V = H.split('private struct HomeLivingCompanionSurface',1)[1].split('// MARK: - Sovereign V12 contextual shortcut deck',1)[0]
PRIMARY = V.split('private var primaryAction:',1)[1].split('private func primaryDetail',1)[0]
DECK = V.split('// MARK: - Discovery deck',1)[1].split('private func destinationName',1)[0]
class PassportTests(unittest.TestCase):
    def test_primary_order_route_and_disclosure_are_siblings(self):
        panel = PRIMARY.split('private func orderPanel(', 1)[1].split('private func reviewSummary', 1)[0]
        route, layout = panel.split('return VStack', 1)
        self.assertEqual(route.count('Button { onSelect(.trackOrder) }'), 1)
        self.assertIn('home.hero.primaryAction', route)
        self.assertNotIn('orderFooter(', route)
        self.assertIn('PPOrderLivingHandoffRail.companionJourney(for: order.statusKey)', route)
        self.assertIn('Text(verbatim: journey.stage)', PRIMARY)
        for variant in ('true', 'false'):
            self.assertIn('orderFooter(order, journey: journey, dial: '+variant+')', layout)
        self.assertIn('expandedOrderID == order.id', layout)
        self.assertIn('.onChange(of: order?.id) { _ in expandedOrderID = nil }', V)
        self.assertIn('home.hero.orderProgress', PRIMARY)
        self.assertIn('home.hero.orderSteps', PRIMARY)
        self.assertIn('.id(order.id)', PRIMARY)

    def test_causal_motion_only_on_confirmed_status(self):
        self.assertIn('enabled: statusMotionAllowed && isOrder', PRIMARY)
        self.assertIn('order.includesReview ? nil : order.statusHint, isOrder: true', PRIMARY)
        self.assertIn('primaryHeadlineBlock(title, explanation: detail, isOrder: false)', PRIMARY)
        self.assertIn('allowsOrderMotion && !reduceMotion && !voiceOverEnabled && !switchControlEnabled && applicationActive', V)
        self.assertIn('.contentTransition(.opacity)', V)
        self.assertIn('.animation(.easeInOut(duration: 0.18), value: value)', V)
        self.assertIn('if #available(iOS 16.0, *), enabled', V)
        dial = H.split('private struct HomeCompanionOrderDial:',1)[1].split('private struct HomeLivingCompanionSurface',1)[0]
        self.assertEqual(dial.count('TimelineView('), 1)
        self.assertIn('if allowsMotion && visible', dial)
        self.assertNotIn('TimelineView', PRIMARY)

    def test_compact_identity_is_opt_in(self):
        self.assertIn('passportStyle: true', H)
        self.assertIn('var passportStyle = false', C)
        self.assertIn('HomeCompanionTag(pet: pet, accent: accentInk, showsAdd: pet == nil)', C)
        self.assertIn('var compactPassport = false', C)
        self.assertIn('compactPassport || typeSize.isAccessibilitySize ? 48 : 64', C)
        self.assertIn('browsingDetail: store.restorePetContextTitle == nil ? store.heroPetContextDetail : nil', H)
        self.assertIn('if signedIn && showsSeparateScope', DECK)
        self.assertIn('onOpenProfiles: store.openPetProfiles', H)
    def test_duplicate_is_removed_only_when_same_action_exists(self):
        self.assertIn('if signedIn && !hasPet && order != nil', DECK)
        self.assertIn('return plan.discovery.filter { $0 != .pets }', DECK)
        self.assertIn('return plan.discovery', DECK)
        self.assertIn('if hasPet {', V)
        self.assertNotIn('home_living_welcome', V)
        self.assertIn('Button(action: onOpenProfiles)', C)
        self.assertIn('case .pets: openPetProfiles()', S)
        self.assertIn('ForEach(actions)', DECK)
    def test_semantic_care_and_scope(self):
        self.assertIn('if reminderTiming == .datePassed { return Color.ppMenuPetsAccent }', V)
        self.assertIn('let tint = care ? careInk : primaryAccentInk', V)
        self.assertIn('reminderDetail.range(of: " · ", options: .backwards)', V)
        self.assertIn('home_living_saved_activity', V)
        self.assertIn('scopeAccent: store.usesCategoryAccentColors ? store.selectedCategory?.accent : nil', H)
        self.assertIn('onRestore: store.restorePetContext', H)
        self.assertIn('home.hero.restorePetScope', C)
        self.assertIn('scopeAccent, traits: traits, on: UIColor.ppSecondarySurface', C)
    def test_destinations_have_fallback_and_policy_unchanged(self):
        self.assertIn('router.openHeroAction(.openMarketplace(selectedMainKind))', S)
        self.assertIn('router.openServices(mainKind: selectedMainKind)', S.split('func performLivingCompanionAction',1)[1].split('func openSelectedPetCare',1)[0])
        self.assertIn('guard state.selectedMainKindID == categoryID', S)
        self.assertIn('if hasOrder { facts.append(.trackOrder) }', P)
        self.assertIn('abs(interval) <= 48 * 3600', P)
    def test_native_accessibility_reflow_and_distinct_destinations(self):
        self.assertIn('typeSize >= .xxLarge', DECK)
        self.assertIn('ForEach(actions)', DECK)
        self.assertIn('case .services: return scheme == .dark ? .ppCareAccent : .ppCarePrimaryAction', DECK)
        self.assertIn('case .careDirectory: return .ppMenuPetsAccent', DECK)
        self.assertIn('minHeight: HomeVisualTokens.minimumTouchTarget', V)
        self.assertIn('chevron.forward', V)
        self.assertIn('isRightToLeft: direction == .rightToLeft', PRIMARY)
    def test_guest_browsing_changes_scope_without_opening_a_category(self):
        self.assertIn('onGuestCategory: store.browseGuestCategory', H)
        browser = V.split('private var guestCategoryBrowser:', 1)[1].split('private func portrait(', 1)[0]
        self.assertIn('Picker(copy("MainCategories"', browser)
        self.assertIn('onGuestCategory(choices[index])', browser)
        self.assertIn('onGuestCategory(category)', browser)
        self.assertIn('(current + choices.count - 1) % choices.count', browser)
        self.assertIn('(current + 1) % choices.count', browser)
        self.assertIn('previous ? "chevron.backward" : "chevron.forward"', browser)
        self.assertIn('if !guestCategories.isEmpty', V)
        flow = S.split('func browseGuestCategory(', 1)[1].split('func selectPet(', 1)[0]
        self.assertIn('guard !state.isUserLoggedIn', flow)
        self.assertIn('state.categories.first(where:', flow)
        self.assertIn('applyCategorySelection(current, navigate: false)', flow)
        self.assertIn('applyCategorySelection(nil, navigate: false)', flow)
        self.assertIn('applyCategorySelection(category, navigate: true)', S)
        self.assertEqual(flow.count('guard navigate else { return }'), 2)
        self.assertIn('pendingCategoryNavigationWorkItem?.cancel()', flow)
        for lang in ('ar', 'en'):
            strings = (R.parents[2] / (lang + '.lproj') / 'Localizable.strings').read_text()
            for key in ('Next','Previous','MainCategories','home_companion_menu_all_categories'):
                self.assertIn('"'+key+'"', strings)

    def test_guest_categories_share_the_hero_only_in_published_order(self):
        rows = H.split('private func renderRows(', 1)[1].split('private func renderRow(', 1)[0]
        for guard in ('publishedModulesInOrder(store.state.config.orderedSectionIDs)',
                      'PPHomeHeroFlags.UseHeroV2', 'store.state.config.useLivingCompanion',
                      '!store.state.isUserLoggedIn', 'PPHomeSectionRegistry.hero',
                      'rows.indices.contains(hero + 1)', 'rows[hero + 1].content',
                      'rail.kind == .discoveryRail'):
            self.assertIn(guard, rows)
        self.assertIn('rows[hero].guestRailTitle = catalogTitle(rail)', rows)
        self.assertEqual(rows.count('rows.remove(at: hero + 1)'), 1)
        self.assertIn('case .discoveryRail:\n            categoryRail()', H)
        self.assertIn('guestRailTitle: row.guestRailTitle', H)
        self.assertIn('guestDiscovery: guestRailTitle.map', H)
        self.assertIn('categoryRail(embeddedInGuestHero: true)', H)
        self.assertIn('onSelect: store.selectCategory', H)

    def test_guest_filter_and_animal_links_have_different_actions(self):
        browser = V.split('private var guestCategoryBrowser:', 1)[1].split('private func guestCategoryContent', 1)[0]
        self.assertIn('if let guestDiscovery', browser)
        self.assertIn('onGuestCategory(choices[index])', browser)
        self.assertIn('standaloneGuestBrowser(', browser)
        group = browser.split('private func unifiedGuestBrowser', 1)[1].split('private func standaloneGuestBrowser', 1)[0]
        self.assertIn('Menu { picker }', group)
        self.assertIn('home.hero.guest.categories', group)
        self.assertIn('home_guest_filter_hint', group)
        self.assertIn('HomeVisualTokens.minimumTouchTarget', group)
        self.assertIn('typeSize >= .xxLarge', group)
        self.assertIn('homeShelfViewportWidth, heroWidth', group)
        self.assertNotIn('DragGesture', group)
        self.assertNotIn('guestCategoryArrow', group)
        strip = C.split('struct HomeCategoriesStripView:', 1)[1].split('struct HomeCategoryRail:', 1)[0]
        self.assertIn('!embeddedInGuestHero && !reduceTransparency', strip)
        self.assertIn('embeddedInGuestHero ? Color.ppSurface : Color.homeCanvas', strip)
        self.assertIn('onSelect(category)', strip)
        self.assertIn('isSelected ? [.isSelected] : []', strip)
        self.assertIn('reduceMotion || voiceOverEnabled || switchControlEnabled', strip)
        for lang in ('ar', 'en'):
            strings = (R.parents[2] / (lang + '.lproj') / 'Localizable.strings').read_text()
            for key in ('home_guest_filter_home', 'home_guest_filter_hint', 'home_guest_open_listings_hint',
                        'home_guest_open_all_hint'):
                self.assertEqual(strings.count('"' + key + '"'), 1)

    def test_only_the_embedded_guest_rail_uses_underlined_names(self):
        strip = C.split('struct HomeCategoriesStripView:', 1)[1].split('struct HomeCategoryRail:', 1)[0]
        self.assertEqual(H.count('categoryRail(embeddedInGuestHero: true)'), 1)
        self.assertIn('private var embeddedInGuestHero: Bool { style == .guestUnderline }', strip)
        self.assertIn('guard embeddedInGuestHero else { return nil }', strip)
        cell = strip.split('private func categoryCell(', 1)[1].split('private func guestLinkHint', 1)[0]
        self.assertEqual(cell.count('onSelect(category)'), 1)
        self.assertNotIn('guard !isSelected', cell)
        guest, portraits = cell.split('if let guestTabs {', 1)[1].split('} else if style == .spotlight', 1)
        self.assertIn('guestTabLabel(', guest)
        self.assertNotIn('portrait(', guest)
        self.assertIn('portrait(category, art: art', portraits)
        self.assertIn('guestLinkHint(for: category)', cell)
        self.assertIn('.accessibilityIdentifier(', cell)
        label = strip.split('private func guestTabLabel(', 1)[1].split('private var spotlightFill', 1)[0]
        for forbidden in ('Image(', 'portrait(', 'AppRemoteImage', 'Button(', 'DragGesture'):
            self.assertNotIn(forbidden, label)
        self.assertIn('Text(verbatim: title)', label)
        self.assertIn('if isSelected {', label)
        self.assertIn('.matchedGeometryEffect(', label)
        self.assertIn('.accessibilityHidden(true)', label)
        self.assertIn('minHeight: PPSpace.xxxxl', label)
        self.assertIn('.fixedSize(horizontal: false, vertical: true)', label)
        self.assertIn('motionIsDisabled ? nil', label)
        self.assertIn('let guestTabs = guestTabLayout', strip)
        self.assertIn('guestTabs?.scrollAnchor ?? .center', strip)
        self.assertIn('.onChange(of: layoutWidth)', strip)

    def test_spotlight_is_only_for_the_signed_in_main_rail(self):
        factory = H.split('private func categoryRail(', 1)[1].split('private func livingCompanionIndex', 1)[0]
        self.assertIn('if store.state.isUserLoggedIn {', factory)
        self.assertIn('style = .spotlight', factory)
        self.assertIn('style = embeddedInGuestHero ? .guestUnderline : .portraits', factory)
        self.assertIn('onSelect: store.selectCategory', factory)
        self.assertIn('style: style', factory)
        bridge = C.split('struct HomeCategoryRail:', 1)[1].split('private var horizontalRail', 1)[0]
        self.assertIn('style: style', bridge)
        strip = C.split('struct HomeCategoriesStripView:', 1)[1].split('struct HomeCategoryRail:', 1)[0]
        self.assertIn('var style: HomeCategoryRailStyle = .portraits', strip)
        self.assertIn('else if style == .spotlight', strip)
        spotlight = strip.split('private func spotlightLabel(', 1)[1].split('private func categoryCell(', 1)[0]
        self.assertIn('art?.railBackdrop', spotlight)
        self.assertIn('PPUniversalMediaRoundedShape', spotlight)
        self.assertIn('motionIsDisabled ? nil', spotlight)
        self.assertIn('captionFont(selected:', spotlight)
        self.assertNotIn('Button(', spotlight)
        self.assertNotIn('onSelect(', spotlight)
        self.assertEqual(strip.count('AppRemoteImage('), 1)
        self.assertIn('failurePlaceholder:', strip)
        self.assertIn('showsRetryAction: false', strip)

    def test_signed_in_all_is_a_paw_and_still_opens_all(self):
        strip = C.split('struct HomeCategoriesStripView:', 1)[1].split('struct HomeCategoryRail:', 1)[0]
        spotlight = strip.split('private func spotlightLabel(', 1)[1].split('private func categoryCell(', 1)[0]
        animal, all_tab = spotlight.split('if let category {', 1)[1].split('} else {', 1)
        self.assertIn('categoryArtwork(category', animal)
        self.assertIn('Image(systemName: "pawprint.fill")', all_tab)
        self.assertNotIn('categoryArtwork(', all_tab)
        self.assertNotIn('allCategoriesPortrait', spotlight)
        self.assertIn('categoryCell(nil, title: HomeModelAdapter.localized("All"', strip)
        self.assertIn('router.openAllCategories()', S)
        self.assertIn('router.openCategory(category)', S)

    def test_guest_portrait_all_borrows_dog_art_without_selecting_dogs(self):
        art = (R/'Data/HomeHeroPortraitStore.swift').read_text()
        self.assertIn('static let allCategoriesPortrait: HomeHeroPetArt = .dog', art)
        strip = C.split('struct HomeCategoriesStripView:', 1)[1].split('struct HomeCategoryRail:', 1)[0]
        self.assertIn('categoryCell(nil, title: HomeModelAdapter.localized("All"', strip)
        self.assertIn('art: .allCategoriesPortrait, isSelected: selected == nil', strip)
        self.assertIn('let imageSource = category ?? categories.first', strip)
        self.assertIn('HomeModelAdapter.mainKindID($0.raw) == HomeHeroPetArt.allCategoriesPortrait.rawValue', strip)
        self.assertIn('let resolvedImageURL = imageSource?.imageURL', strip)
        self.assertIn('art: HomeHeroPetArt(rawValue: kindID), isSelected: selected == kindID', strip)
        self.assertIn('onSelect(category)', strip)
        self.assertIn('return guestShop ? .allCategoriesPortrait : nil', V)
        self.assertIn('return HomeHeroPetArt(rawValue: discoveryCategoryID)', V)
        self.assertIn('guard let selectedID = state.selectedMainKindID else { return nil }', S)

    def test_guest_cover_keeps_area_and_primary_action_separate(self):
        self.assertIn('RoundedRectangle(cornerRadius: HomeVisualTokens.cardCorner, style: .continuous)', V)
        self.assertIn('if !signedIn {\n                guestCover', V)
        guest = V.split('private var guestCover:', 1)[1].split('private func portrait(', 1)[0]
        self.assertIn('gentleGreeting', guest)
        self.assertIn('home.hero.gentleGreeting', V)
        self.assertIn('if plan.primary == .retry', guest)
        self.assertIn('guestShopLabel(label, fullWidth: false)', guest)
        self.assertIn('guestShopLabel(label, fullWidth: true)', guest)
        self.assertLess(guest.index('gentleGreeting'), guest.index('guestShoppingPanel'))
        self.assertLess(guest.index('guestShoppingPanel'), guest.index('guestCategoryBrowser'))
        self.assertIn('Button { onSelect(.shop) }', guest)
        self.assertNotIn('order.', guest)
        self.assertNotIn('reminderDetail', guest)
        self.assertIn('portrait(art, width: side)', guest)
        self.assertIn('.id(art)', V)
        self.assertIn('guard typeSize < .xxLarge, viewportWidth >= 360 else { return nil }', V)
        # Guest privacy: never expose cached user name when not signed in
        self.assertIn('guard store.state.isUserLoggedIn', H)
        self.assertIn('greetingUserName: petID == nil ? livingCompanionGreetingName : nil', H)
        # Localized greeting keys present in both Arabic and English
        base = Path(__file__).resolve().parents[1] / 'Pure Pets'
        for lang in ('ar', 'en'):
            strings = (base / f'{lang}.lproj' / 'Localizable.strings').read_text()
            for key in (
                'home_living_greeting_morning',
                'home_living_greeting_afternoon',
                'home_living_greeting_evening',
                'home_living_greeting_morning_name',
                'home_living_greeting_afternoon_name',
                'home_living_greeting_evening_name',
                'home_living_greeting_guest_subtitle',
                'home_living_greeting_signed_subtitle',
            ):
                self.assertIn(f'"{key}"', strings)
if __name__ == '__main__': unittest.main()
