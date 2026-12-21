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
        self.assertIn('compactPassport: true', C)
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
